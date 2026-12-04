import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'model.dart';
import 'rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

/// Rules config from tuning `games.pinkani` with the seats' paddle speeds and (fair play) paddle half widths.
PinkaniConfig pinkaniConfig(TuningGamesPinkani g, {required int speedA, required int speedB, int? halfA, int? halfB}) =>
    PinkaniConfig(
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
      halfA: halfA,
      halfB: halfB,
    );

/// Pinkání at the table (specs/games/pinkani.md v1): each seat leads its paddle along its own edge with any finger
/// in its half, both at once; in solo the guide sends the same move actions every `aiReact` ticks.
class PinkaniGame extends StatefulWidget {
  const PinkaniGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (court, rim, middle line, ball, the players); null or a missing slot draws by code (L0).
  final Skin? skin;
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

  /// World art (specs/pack.md): court, rim, middle line, ball and each team's player behind its paddle.
  ui.Image? _lightImg, _edgeImg, _lineImg, _ballImg;
  final Map<int, SpriteSheet> _players = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_lightImg, _edgeImg, _lineImg, _ballImg].nonNulls.length + _players.length;

  /// The player's role in the world's cast.
  static const _playerRole = Role.runner;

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
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final light = await skin.image('board.light');
    final edge = await skin.image('board.edge');
    final line = await skin.image('board.line');
    final ball = await skin.image('props.ball');
    final players = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, _playerRole);
      if (sheet != null) players[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _lightImg = light;
      _edgeImg = edge;
      _lineImg = line;
      _ballImg = ball;
      _players.addAll(players);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    final guide = _s.mode == SeatMode.solo;
    resetShell(first: first);
    // The guide sits at physical B; its rules seat depends on the draw.
    final guideSeat = rulesOf(Seat.b);
    final guideSpeed = _g.aiSpeed[_s.aiLevel - 1];
    // Fair play (8.4, realtime): the stronger seat (the helped seat's opponent) gets a smaller, slower paddle.
    final rt = _s.tuning.handicap.realtime;
    int edgeAgainst(Seat r) => handicapEdge(phys(r.other));
    int speed(Seat r) =>
        ((guide && guideSeat == r ? guideSpeed : _g.paddleSpeed) * rt.speedScale[edgeAgainst(r)]).round();
    int half(Seat r) => (_g.paddleHalf * rt.paddleScale[edgeAgainst(r)]).round();
    _st = _rules.start(
      pinkaniConfig(_g, speedA: speed(Seat.a), speedB: speed(Seat.b), halfA: half(Seat.a), halfB: half(Seat.b)),
      roundSeed,
    );
    _ai = seatAiPrng(roundSeed, guideSeat);
    _aiClock = 0;
    _tutTicks = 0;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): show, try, praise; the clock stands between steps.
      _tut = TutorialRun(
        tutorials['pinkani']!,
        PinkaniTutorial(_rules, pinkaniConfig(_g, speedA: _g.paddleSpeed, speedB: _g.paddleSpeed)),
        _st,
      );
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PinkaniState, PinkaniAction>? _tut;
  bool _tutorialSeen = false;

  /// Clock ticks of a tutorial move still to play on screen; then the step is done.
  int _tutTicks = 0;
  VoidCallback? _afterTutTicks;

  /// Shows a tutorial move: the move now, then its ticks one by one (the same state the run already has).
  void _playTut(PinkaniAction a, VoidCallback then) {
    final adapter = _tut!.adapter as PinkaniTutorial;
    _st = _rules.apply(_st, a);
    _tutTicks = adapter.ticks;
    _afterTutTicks = then;
    setState(() {});
  }

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step || _tutTicks > 0) return;
      final before = _st;
      final a = tut.playDemo();
      _st = before;
      _playTut(a, () => setState(() {}));
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null || !mounted) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
      _tutTicks = 0;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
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
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(PinkaniAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    if (_tut == null) {
      final events = _rules.events(prev, a, _st);
      if (events.isNotEmpty) shellEvents(events);
    }
    if (_st.hits > prev.hits) _s.sound.play('flip');
    if (_st.scoreA != prev.scoreA || _st.scoreB != prev.scoreB || _st.over) {
      if (!_st.over) _s.sound.play('goal');
      _aiClock = 0;
      setState(() {});
      if (_st.over) afterMove();
    }
  }

  void _ticks(int n) {
    if (_tut != null) {
      // Tutorial: the clock only runs out a move's ticks, then stands again.
      for (var k = 0; k < n && _tutTicks > 0 && !_st.over; k++) {
        _tutTicks--;
        _apply(const PinkaniAction.tick(1));
        if (_tutTicks == 0) {
          final then = _afterTutTicks;
          _afterTutTicks = null;
          then?.call();
        }
      }
      widget.onState?.call(_st);
      return;
    }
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
    final tut = _tut;
    if (tut != null) {
      // Tutorial: the tap picks the nearest of the few targets; only the expected one plays (8.1).
      if (!tut.waitsForPlayer || _tutTicks > 0 || p.phase != PointerPhase.down) return;
      final options = tut.adapter.legal(_st).where((a) => a.by == Seat.a).toList()
        ..sort((u, v) => (u.x - x).abs().compareTo((v.x - x).abs()));
      final before = _st;
      if (options.isEmpty || !tut.tryMove(options.first)) return;
      _st = before;
      _playTut(options.first, () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
      return;
    }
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
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && _tutTicks == 0 ? Seat.a : null)
                  : playing
                  ? HalfTouch((local) => local.dy >= size.height / 2 ? Seat.a : Seat.b)
                  : const TurnTouch(null),
              onTable: (p) => _onTable(p, size),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          buttonDp: tableTuning.buttonDp,
          onNext: _tutTicks == 0 && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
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
    final edge = g._edgeImg, light = g._lightImg, lineImg = g._lineImg;
    if (edge != null) {
      paintTexture(canvas, edge, court.inflate(r / 2), tileDp: court.width / 2);
    } else {
      canvas.drawRect(court.inflate(r / 2), Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    if (light != null) {
      paintTexture(canvas, light, court, tileDp: court.width / 3);
    } else {
      canvas.drawRect(court, Paint()..color = const Color(Tokens.colorBoardLight));
    }
    if (lineImg != null) {
      // The line tile carries its line across the middle: one row of tiles centred on the middle line.
      final tile = court.width / 6;
      final mid = view.p(0, c.h / 2).dy;
      paintTexture(canvas, lineImg, Rect.fromLTWH(court.left, mid - tile / 2, court.width, tile), tileDp: tile);
    } else {
      final line = Paint()
        ..color = const Color(Tokens.colorBoardDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2, r / 3);
      // Dashed middle line.
      for (var x = 0; x < c.w; x += 2 * c.ballR * 2) {
        canvas.drawLine(view.p(x, c.h / 2), view.p(math.min(c.w, x + 2 * c.ballR), c.h / 2), line);
      }
    }
    void paddle(Seat seat, int color, int dark) {
      final p = s.paddle(seat);
      final player = g._players[seat == Seat.a ? 0 : 1];
      if (player != null) {
        // The team's player stands at its own edge behind the paddle, facing its seat.
        final edgeY = seat == Seat.a ? 0 : c.h;
        paintFigure(canvas, player, view.p(p.x, edgeY), view.k * c.paddleY * 1.15, angle: seat == Seat.a ? 0 : math.pi);
      }
      final front = seat == Seat.a ? c.paddleY : c.h - c.paddleY;
      final back = seat == Seat.a ? front - 2 * c.ballR : front + 2 * c.ballR;
      final half = c.halfOf(seat);
      final rect = Rect.fromPoints(view.p(p.x - half, front), view.p(p.x + half, back));
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), Paint()..color = Color(dark));
      canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(r / 3), Radius.circular(r)), Paint()..color = Color(color));
    }

    paddle(Seat.a, Tokens.colorTeamA, Tokens.colorTeamADark);
    paddle(Seat.b, Tokens.colorTeamB, Tokens.colorTeamBDark);
    final ballImg = g._ballImg;
    if (ballImg != null) {
      paintProp(canvas, ballImg, Rect.fromCircle(center: view.p(s.ball.x, s.ball.y), radius: r * 1.1));
    } else {
      canvas.drawCircle(view.p(s.ball.x, s.ball.y), r, Paint()..color = const Color(Tokens.colorCardBall));
    }
  }

  @override
  bool shouldRepaint(_CourtPainter old) => true;
}
