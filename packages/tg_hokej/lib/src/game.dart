import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

/// Vzdušný hokej at the table (specs/games/hokej.md v3): both seats lead a mallet in their half with any finger;
/// in solo the guide sends the same move actions every `aiReact` ticks.
class HokejGame extends StatefulWidget {
  const HokejGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(HokejV2State state)? onState;

  /// The world's art (rink, rim, puck, the teams' players); null or missing slots draw L0.
  final Skin? skin;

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
    _loadSkin();
  }

  ui.Image? _table, _edge, _puck;
  final Map<int, SpriteSheet> _players = {};

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_table, _edge, _puck].whereType<ui.Image>().length + _players.length;

  /// The rink surface and rim, the puck and each team's player standing on its mallet, decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final table = await skin.image('board.table');
    final edge = await skin.image('board.edge');
    final puck = await skin.image('props.puck');
    final players = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.runner);
      if (sheet != null) players[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _table = table;
      _edge = edge;
      _puck = puck;
      _players.addAll(players);
    });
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
    // Fair play (8.4, realtime): the stronger seat (the helped seat's opponent) gets a smaller, slower mallet.
    final rt = _s.tuning.handicap.realtime;
    int edgeAgainst(Seat r) => handicapEdge(phys(r.other));
    int speed(Seat r) =>
        ((guide && guideSeat == r ? guideSpeed : _g.malletSpeed) * rt.speedScale[edgeAgainst(r)]).round();
    int mallet(Seat r) => (_g.malletR * rt.paddleScale[edgeAgainst(r)]).round();
    _st = _rules.start(
      HokejV2Config(
        base,
        speedA: speed(Seat.a),
        speedB: speed(Seat.b),
        malletA: mallet(Seat.a),
        malletB: mallet(Seat.b),
      ),
    );
    _aiClock = 0;
    _tutTicks = 0;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): show, try, praise; the clock stands between steps.
      final plain = HokejV2Config(base, speedA: _g.malletSpeed, speedB: _g.malletSpeed);
      _tut = TutorialRun(tutorials['hokej']!, HokejTutorial(_rules, plain), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<HokejV2State, HokejV2Action>? _tut;
  bool _tutorialSeen = false;

  /// Clock ticks of a tutorial move still to play on screen; then [_afterTutTicks].
  int _tutTicks = 0;
  VoidCallback? _afterTutTicks;

  /// Shows a tutorial move: the move now, then its ticks one by one (the same state the run already has).
  void _playTut(HokejV2Action a, VoidCallback then) {
    final adapter = _tut!.adapter as HokejTutorial;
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
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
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

  void _apply(HokejV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    if (_tut == null) {
      final events = _rules.events(prev, a, _st);
      if (events.isNotEmpty) shellEvents(events);
    }
    if (_st.goalsA != prev.goalsA || _st.goalsB != prev.goalsB || _st.over) {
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
        _apply(const HokejV2Action.tick(1));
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
    final tut = _tut;
    if (tut != null) {
      // Tutorial: the tap picks the nearest of the few targets; only the expected one plays (8.1).
      if (!tut.waitsForPlayer || _tutTicks > 0 || p.phase != PointerPhase.down) return;
      int d2(HokejV2Action a) => (a.x - t.x) * (a.x - t.x) + (a.y - t.y) * (a.y - t.y);
      final options = tut.adapter.legal(_st).where((a) => a.by == Seat.a).toList()
        ..sort((u, v) => d2(u).compareTo(d2(v)));
      final before = _st;
      if (options.isEmpty || !tut.tryMove(options.first)) return;
      _st = before;
      _playTut(options.first, () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
      return;
    }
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
    final rim = RRect.fromRectAndRadius(rink.inflate(6), Radius.circular(view.k * 400));
    final ice = RRect.fromRectAndRadius(rink, Radius.circular(view.k * 350));
    final edge = g._edge, table = g._table;
    if (edge != null) {
      paintTexture(canvas, edge, rim.outerRect, rrect: rim, tile: rink.shortestSide / 3);
    } else {
      canvas.drawRRect(rim, Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    if (table != null) {
      paintTexture(canvas, table, ice.outerRect, rrect: ice);
    } else {
      canvas.drawRRect(ice, Paint()..color = const Color(Tokens.colorBoardLight));
    }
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
    void mallet(int x, int y, int r, int color, int dark) {
      final o = view.p(x, y);
      canvas.drawCircle(o, view.k * r, Paint()..color = Color(dark));
      canvas.drawCircle(o, view.k * r * 0.72, Paint()..color = Color(color));
      canvas.drawCircle(o, view.k * r * 0.3, Paint()..color = Color(dark));
    }

    mallet(s.a.x, s.a.y, s.config.malletA, Tokens.colorTeamA, Tokens.colorTeamADark);
    mallet(s.b.x, s.b.y, s.config.malletB, Tokens.colorTeamB, Tokens.colorTeamBDark);
    // The team's player rides its mallet, facing its own seat (rules A = team 0 at the bottom).
    for (final (team, m, r, facing) in [(0, s.a, s.config.malletA, 0.0), (1, s.b, s.config.malletB, math.pi)]) {
      final sheet = g._players[team];
      if (sheet != null) paintFigure(canvas, sheet, view.p(m.x, m.y), view.k * r * 1.8, angle: facing, shadow: true);
    }
    // The puck stays on top, so it never hides behind a player.
    final puck = g._puck;
    if (puck != null) {
      paintDisc(canvas, puck, view.p(s.puck.x, s.puck.y), view.k * c.puckR);
    } else {
      canvas.drawCircle(
        view.p(s.puck.x, s.puck.y),
        view.k * c.puckR,
        Paint()..color = const Color(Tokens.colorCardPuck),
      );
    }
  }

  @override
  bool shouldRepaint(_RinkPainter old) => true;
}
