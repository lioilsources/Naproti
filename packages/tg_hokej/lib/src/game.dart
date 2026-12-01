import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Vzdušný hokej at the table (specs/games/hokej.md v3): both seats lead a mallet in their half with any finger;
/// in solo the guide sends the same move actions every `aiReact` ticks.
class HokejGame extends StatefulWidget {
  const HokejGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(HokejV2State state)? onState;

  @override
  State<HokejGame> createState() => _HokejGameState();
}

class _HokejGameState extends State<HokejGame> with TickerProviderStateMixin, TableShell<HokejGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesHokej get _g => _s.tuning.games.hokej;

  final _rules = HokejTable();
  late HokejV2State _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  int _aiClock = 0;
  final _ai = Prng(1); // unused by the hockey automaton (spec "AI")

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
    final base = HokejConfig.fromTuning(_g, _s.aiLevel);
    resetShell(first: first);
    // The guide sits at physical B; its rules seat depends on the draw.
    final guideSeat = rulesOf(Seat.b);
    final guideSpeed = _g.aiSpeed[_s.aiLevel - 1];
    _st = _rules.start(
      HokejV2Config(
        base,
        speedA: guide && guideSeat == Seat.a ? guideSpeed : _g.malletSpeed,
        speedB: guide && guideSeat == Seat.b ? guideSpeed : _g.malletSpeed,
      ),
    );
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

  void _apply(HokejV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    if (_st.goalsA != prev.goalsA || _st.goalsB != prev.goalsB || _st.over) {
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
        _apply(const HokejV2Action.timeout());
        break;
      }
      if (_s.mode == SeatMode.solo && _st.pause == 0 && ++_aiClock >= react) {
        _aiClock = 0;
        _apply(_rules.aiAction(_st, rulesOf(Seat.b), _s.aiLevel, _ai));
      }
      _apply(const HokejV2Action.tick(1));
    }
    widget.onState?.call(_st);
  }

  WorldView _world(Size size) => WorldView.fit(size, 0, 0, _g.w.toDouble(), _g.h.toDouble());

  /// Physical point → rules world point (rules A at the bottom unless [flip]).
  ({int x, int y}) _toRules(Offset local, Size size) {
    final w = _world(size).toWorld(flip ? Offset(size.width - local.dx, size.height - local.dy) : local);
    return (x: w.x.round(), y: w.y.round());
  }

  void _onTable(SeatPointer p, Size size) {
    if (p.phase == PointerPhase.up || p.phase == PointerPhase.cancel || !playing || _st.over) return;
    if (isGuide(p.seat)) return;
    final t = _toRules(p.local, size);
    _apply(HokejV2Action.move(rulesOf(p.seat), t.x, t.y));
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
              builder: (context, _) => CustomPaint(size: size, painter: _RinkPainter(this, _world(size))),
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
        score: '${_st.goalsOf(rulesSeat)}',
        toMove: playing,
        guide: isGuide(p),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The rink in rules coordinates (A at the bottom), turned 180° when [flip].
class _RinkPainter extends CustomPainter {
  _RinkPainter(this.g, this.view);

  final _HokejGameState g;
  final WorldView view;

  @override
  void paint(Canvas canvas, Size size) {
    final c = g._g;
    final s = g._st;
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final rink = Rect.fromPoints(view.p(0, 0), view.p(c.w, c.h));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rink.inflate(6), Radius.circular(view.k * 400)),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rink, Radius.circular(view.k * 350)),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    final line = Paint()
      ..color = const Color(Tokens.colorBoardDark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, view.k * 40);
    canvas.drawLine(view.p(0, c.h / 2), view.p(c.w, c.h / 2), line);
    canvas.drawCircle(view.p(c.w / 2, c.h / 2), view.k * 900, line);
    // Goals: A's at the bottom, B's at the top, in the team colours.
    for (final (y, color) in [(0, Tokens.colorTeamA), (c.h, Tokens.colorTeamB)]) {
      canvas.drawLine(
        view.p(c.w / 2 - c.goalHalf, y),
        view.p(c.w / 2 + c.goalHalf, y),
        Paint()
          ..color = Color(color)
          ..strokeWidth = math.max(4, view.k * 160),
      );
    }
    void mallet(int x, int y, int color, int dark) {
      final o = view.p(x, y);
      canvas.drawCircle(o, view.k * c.malletR, Paint()..color = Color(dark));
      canvas.drawCircle(o, view.k * c.malletR * 0.72, Paint()..color = Color(color));
      canvas.drawCircle(o, view.k * c.malletR * 0.3, Paint()..color = Color(dark));
    }

    mallet(s.a.x, s.a.y, Tokens.colorTeamA, Tokens.colorTeamADark);
    mallet(s.b.x, s.b.y, Tokens.colorTeamB, Tokens.colorTeamBDark);
    canvas.drawCircle(view.p(s.puck.x, s.puck.y), view.k * c.puckR, Paint()..color = const Color(Tokens.colorCardPuck));
  }

  @override
  bool shouldRepaint(_RinkPainter old) => true;
}
