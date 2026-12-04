import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:mg_physics/mg_physics.dart' show aimR;
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

part 'course.dart';

/// Minigolf at the table (specs/games/minigolf.md v2): six holes seen from above, strokes alternate. The course
/// turns to the seat to move (directional court, 4.2) and tilts to it once the ball has stopped (4.8).
class MinigolfGame extends StatefulWidget {
  const MinigolfGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, rim, ball); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(MinigolfV2State state)? onState;

  @override
  State<MinigolfGame> createState() => _MinigolfGameState();
}

class _MinigolfGameState extends State<MinigolfGame> with TickerProviderStateMixin, TableShell<MinigolfGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesMinigolf get _g => _s.tuning.games.minigolf;

  final _rules = MinigolfTable();
  late MinigolfV2State _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// The putt being shown: the state before it, the ball's path (world u) and its start time.
  ({MinigolfV2State before, Seat seat, List<Offset> path, double t0})? _anim;

  /// The finger pulling back from the ball (court coordinates).
  Offset? _drag;
  ({MinigolfV2Action action, Seat seat})? _hint;
  MessageKey? _toast;
  Timer? _hintTimer, _toastTimer;

  /// World art (specs/pack.md): the table under the course, its rim and the balls.
  ui.Image? _tableImg, _edgeImg, _ballImg;

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_tableImg, _edgeImg, _ballImg].nonNulls.length;

  @override
  void initState() {
    super.initState();
    initShell();
    _court = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _t.rotateCourtMs),
    );
    _ticker = createTicker(_onFrame)..start();
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final table = await skin.image('board.table');
    final edge = await skin.image('board.edge');
    final ball = await skin.image('props.ball');
    if (!mounted) return;
    setState(() {
      _tableImg = table;
      _edgeImg = edge;
      _ballImg = ball;
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    final guide = _s.mode == SeatMode.solo ? rulesOf(Seat.b) : null;
    final gs = _g.guideScatter[_s.aiLevel - 1];
    // Fér hra (8.4): the helped seat's putts drop into a bigger cup.
    _st = _rules.start(
      MinigolfTableConfig.fromTuning(
        _g,
        scatterA: guide == Seat.a ? gs : null,
        scatterB: guide == Seat.b ? gs : null,
        cupRA: (_g.cupR * _targetScale(phys(Seat.a))).round(),
        cupRB: (_g.cupR * _targetScale(phys(Seat.b))).round(),
      ),
      roundSeed,
    );
    _anim = null;
    _drag = null;
    _hint = null;
    _toast = null;
    _tutTry = false;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules without scatter, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['minigolf']!, MinigolfTutorial(_rules, minigolfTutorialConfig(_g)), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    _court.value = _courtFor(phys(Seat.a));
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, `handicap.sport`): aim line length and cup size of a physical seat.
  double _aimScale(Seat p) => _s.tuning.handicap.sport.aimScale[handicapEdge(p)];
  double _targetScale(Seat p) => _s.tuning.handicap.sport.targetScale[handicapEdge(p)];

  TutorialRun<MinigolfV2State, MinigolfV2Action>? _tut;
  bool _tutorialSeen = false;

  /// True while the player's tutorial putt rolls (the next step follows when it stops).
  bool _tutTry = false;

  /// Plays the guide's demo putt of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _show(before, a, tut.state);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
      _drag = null;
      _toast = null;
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
    _hintTimer?.cancel();
    _toastTimer?.cancel();
    _ticker.dispose();
    _court.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// The course turns to the seat to move only when two people sit face to face (solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _anim != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      final prev = _st;
      _st = _rules.apply(prev, const MinigolfV2Action.timeout());
      shellEvents(_rules.events(prev, const MinigolfV2Action.timeout(), _st));
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _putt(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    }, also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})]);
  }

  void _putt(MinigolfV2Action a) {
    final before = _st;
    final after = _rules.apply(before, a);
    shellEvents(_rules.events(before, a, after));
    _show(before, a, after);
  }

  /// Shows the putt [a] from [before] rolling to [after] (the game's putt or the tutorial's).
  void _show(MinigolfV2State before, MinigolfV2Action a, MinigolfV2State after) {
    final path = <Offset>[];
    _rules.simulate(before, a, onStep: (b) => path.add(Offset(b.x.toDouble(), b.y.toDouble())));
    _st = after;
    widget.onState?.call(_st);
    _s.sound.play('place');
    seesaw.swingTo(null);
    setState(() {
      _hint = null;
      _drag = null;
      _anim = (before: before, seat: a.by!, path: path, t0: _frame.value);
    });
  }

  /// Steps shown so far of the running putt (`steps_per_frame` at 60 frames a second).
  int _shownSteps(double now) => ((now - _anim!.t0) * _g.stepsPerFrame * 60).floor();

  void _onFrame(Duration d) {
    _frame.value = d.inMicroseconds / 1e6;
    final a = _anim;
    if (a == null || _shownSteps(_frame.value) < a.path.length) return;
    final key = switch (_st.last) {
      'cup' => MessageKey.minigolfHoled,
      'water' => MessageKey.minigolfWater,
      'cap' => MessageKey.minigolfPicked,
      _ => null,
    };
    if (key == MessageKey.minigolfHoled) _s.sound.play('goal');
    if (key != null) {
      _toastTimer?.cancel();
      _toastTimer = Timer(Duration(milliseconds: _g.toastMs), () => mounted ? setState(() => _toast = null) : null);
    }
    setState(() {
      _anim = null;
      _toast = key ?? _toast;
    });
    if (_tut != null) {
      // The tutorial: praise follows the player's putt; the guide's demo waits for "next".
      if (_tutTry) {
        _tutTry = false;
        Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
      }
      return;
    }
    afterMove();
  }

  /// Where the mover's ball is now: on its path while a putt runs.
  Offset? _movingBall(double now) {
    final a = _anim;
    if (a == null) return null;
    if (a.path.isEmpty) return null;
    return a.path[math.min(a.path.length - 1, math.max(0, _shownSteps(now)))];
  }

  void _onTable(SeatPointer p, _Course c) {
    final tut = _tut;
    if (tut != null && (!tut.waitsForPlayer || _tutTry || p.seat != Seat.a)) return;
    if (_physToMove != p.seat || _busy) return;
    final at = c.court(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        final b = _st.ball(_st.turn);
        if ((at - c.view.p(b.x, b.y)).distance <= _g.grabDp) setState(() => _drag = at);
      case PointerPhase.move:
        if (_drag != null) setState(() => _drag = at);
      case PointerPhase.up:
        final a = _drag == null ? null : _fromDrag(c, at);
        setState(() => _drag = null);
        if (a == null || !_rules.legal(_st, a)) return;
        if (tut != null) {
          final before = _st;
          if (tut.tryMove(a)) {
            _tutTry = true;
            _show(before, a, tut.state);
          }
          return;
        }
        _putt(a);
      case PointerPhase.cancel:
        setState(() => _drag = null);
    }
  }

  /// Pull back from the ball: the putt goes the other way, the pull length is the power.
  MinigolfV2Action? _fromDrag(_Course c, Offset finger) {
    final b = _st.ball(_st.turn);
    final pull = c.view.p(b.x, b.y) - finger;
    final power = dragPower(pull.dx, pull.dy, c.size.height * _g.dragFullShare);
    if (power == 0) return null;
    final len = pull.distance;
    final ax = b.x + (pull.dx / len * aimR).round(), ay = b.y - (pull.dy / len * aimR).round();
    return MinigolfV2Action.putt(_st.turn, ax, ay, power);
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed, seat));
    guideSpeak(hintKey(_rules.explain(_st, a)));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, seat: p));
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: _t.apronMinDp,
            square: false,
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 18,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame, _court]),
              builder: (context, _) => CustomPaint(size: size, painter: _CoursePainter(this, _courseOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _courseOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Course _courseOf(Size size) => _Course(
    size,
    (_anim?.before ?? _st).config.hole((_anim?.before ?? _st).hole.clamp(1, 6)),
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
    angle: _court.value * math.pi,
  );

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          buttonDp: _t.buttonDp,
          onNext: !_busy && !_tutTry && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final seat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final shown = _anim?.before ?? _st;
    final ball = shown.ball(seat);
    final hole = shown.hole.clamp(1, 6);
    final line = tr(locale, MessageKey.minigolfHole, {
      'n': hole,
      'par': shown.config.hole(hole).par,
      's': ball.strokes,
    });
    final first = toMove && !isGuide(p) && _st.hole == 1 && ball.strokes == 0;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${ball.total}',
        toMove: toMove,
        notice: _toast != null
            ? tr(locale, _toast!)
            : _hint?.seat == p
            ? tr(locale, hintKey(_rules.explain(_st, _hint!.action)))
            : (first ? tr(locale, MessageKey.minigolfAim) : line),
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && !_busy ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
