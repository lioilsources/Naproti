import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'model.dart';
import 'rules.dart';

/// Rules config from tuning `games.pinkani` with the seats' paddle speeds.
PinkaniConfig pinkaniConfig(TuningGamesPinkani g, {required int speedA, required int speedB}) => PinkaniConfig(
  w: g.w,
  h: g.h,
  ballR: g.ballR,
  paddleHalf: g.paddleHalf,
  paddleY: g.paddleY,
  speedStart: g.speedStart,
  speedStep: g.speedStep,
  speedMax: g.speedMax,
  bend: g.bend,
  serveBend: g.serveBend,
  aiError: g.aiError,
  aiAttack: g.aiAttack,
  points: g.points,
  pointPause: g.pointPause,
  rallyStreak: g.rallyStreak,
  starMargins: g.starMargins,
  speedA: speedA,
  speedB: speedB,
);

/// Pinkání at the table (specs/games/pinkani.md v1): each seat leads its paddle along its own edge with any finger
/// in its half, both at once; in solo the guide sends the same move actions every `aiReact` ticks.
class PinkaniGame extends StatefulWidget {
  const PinkaniGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(PinkaniState state)? onState;

  @override
  State<PinkaniGame> createState() => _PinkaniGameState();
}

class _PinkaniGameState extends State<PinkaniGame> with TickerProviderStateMixin, TableShell<PinkaniGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPinkani get _g => _s.tuning.games.pinkani;

  final _rules = PinkaniRules();
  late PinkaniState _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  int _aiClock = 0;
  late Prng _ai;

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play,
      ticks: _ticks,
      frame: () => _frame.value++,
    );
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    final guide = _s.mode == SeatMode.solo;
    resetShell(first: first);
    // The guide sits at physical B; its rules seat depends on the draw.
    final guideSeat = rulesOf(Seat.b);
    final guideSpeed = _g.aiSpeed[_s.aiLevel - 1];
    _st = _rules.start(
      pinkaniConfig(
        _g,
        speedA: guide && guideSeat == Seat.a ? guideSpeed : _g.paddleSpeed,
        speedB: guide && guideSeat == Seat.b ? guideSpeed : _g.paddleSpeed,
      ),
      roundSeed,
    );
    _ai = seatAiPrng(roundSeed, guideSeat);
    _aiClock = 0;
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(PinkaniAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    if (_st.hits > prev.hits) _s.sound.play('flip');
    if (_st.scoreA != prev.scoreA || _st.scoreB != prev.scoreB || _st.over) {
      if (!_st.over) _s.sound.play('goal');
      _aiClock = 0;
      setState(() {});
      if (_st.over) afterMove();
    }
  }

  void _ticks(int n) {
    final react = _g.aiReact[_s.aiLevel - 1];
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const PinkaniAction.timeout());
        break;
      }
      if (_s.mode == SeatMode.solo && ++_aiClock >= react) {
        _aiClock = 0;
        _apply(_rules.aiAction(_st, rulesOf(Seat.b), _s.aiLevel, _ai));
      }
      _apply(const PinkaniAction.tick(1));
    }
    widget.onState?.call(_st);
  }

  WorldView _world(Size size) => WorldView.fit(size, 0, 0, _g.w.toDouble(), _g.h.toDouble());

  void _onTable(SeatPointer p, Size size) {
    if (p.phase == PointerPhase.up || p.phase == PointerPhase.cancel || !playing || _st.over) return;
    if (isGuide(p.seat)) return;
    final local = flip ? Offset(size.width - p.local.dx, size.height - p.local.dy) : p.local;
    final x = _world(size).toWorld(local).x.round();
    _apply(PinkaniAction.move(rulesOf(p.seat), x));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final t = tableTuning;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: t.apronMinDp,
            square: false,
            aspect: _g.w / _g.h,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(size: size, painter: _CourtPainter(this, _world(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () =>
                  playing ? HalfTouch((local) => local.dy >= size.height / 2 ? Seat.a : Seat.b) : const TurnTouch(null),
              onTable: (p) => _onTable(p, size),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(rulesSeat)}',
        toMove: playing,
        guide: isGuide(p),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The court in rules coordinates (A at the bottom), turned 180° when [flip]. Sizes come from the rules config.
class _CourtPainter extends CustomPainter {
  _CourtPainter(this.g, this.view);

  final _PinkaniGameState g;
  final WorldView view;

  @override
  void paint(Canvas canvas, Size size) {
    final c = g._st.config;
    final s = g._st;
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final court = Rect.fromPoints(view.p(0, 0), view.p(c.w, c.h));
    final r = view.k * c.ballR;
    canvas.drawRect(court.inflate(r / 2), Paint()..color = const Color(Tokens.colorBoardEdge));
    canvas.drawRect(court, Paint()..color = const Color(Tokens.colorBoardLight));
    final line = Paint()
      ..color = const Color(Tokens.colorBoardDark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, r / 3);
    // Dashed middle line.
    for (var x = 0; x < c.w; x += 2 * c.ballR * 2) {
      canvas.drawLine(view.p(x, c.h / 2), view.p(math.min(c.w, x + 2 * c.ballR), c.h / 2), line);
    }
    void paddle(Seat seat, int color, int dark) {
      final p = s.paddle(seat);
      final front = seat == Seat.a ? c.paddleY : c.h - c.paddleY;
      final back = seat == Seat.a ? front - 2 * c.ballR : front + 2 * c.ballR;
      final rect = Rect.fromPoints(view.p(p.x - c.paddleHalf, front), view.p(p.x + c.paddleHalf, back));
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), Paint()..color = Color(dark));
      canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(r / 3), Radius.circular(r)), Paint()..color = Color(color));
    }

    paddle(Seat.a, Tokens.colorTeamA, Tokens.colorTeamADark);
    paddle(Seat.b, Tokens.colorTeamB, Tokens.colorTeamBDark);
    canvas.drawCircle(view.p(s.ball.x, s.ball.y), r, Paint()..color = const Color(Tokens.colorCardBall));
  }

  @override
  bool shouldRepaint(_CourtPainter old) => true;
}
