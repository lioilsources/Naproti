import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'config.dart';
import 'rules.dart';
import 'throw.dart';
import 'tutorial.dart';

part 'field.dart';

/// One body of a recorded step: position (u) and whether it is still in play.
typedef _Pos = ({int x, int y, bool on});

/// Plechovky at the table (specs/games/plechovky.md v1): the field turns to the thrower (directional court, 4.2),
/// who swipes from their edge towards the pyramid; the table tilts to the thrower once everything rests (4.8).
class PlechovkyGame extends StatefulWidget {
  const PlechovkyGame({super.key, required this.setup, required this.onExit, this.skin, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art: `props.can` and `props.ball`; without them the code draws them (L0).
  final Skin? skin;
  final void Function(PlechovkyState state)? onState;

  @override
  State<PlechovkyGame> createState() => _PlechovkyGameState();
}

class _PlechovkyGameState extends State<PlechovkyGame> with TickerProviderStateMixin, TableShell<PlechovkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPlechovky get _g => _s.tuning.games.plechovky;

  final _rules = PlechovkyRules();
  late PlechovkyState _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  ui.Image? _canImage, _ballImage;

  /// The ball being shown: the state before it, every step's bodies, the cans after it and its start time.
  ({PlechovkyState before, List<List<_Pos>> steps, List<Can> after, double t0})? _anim;

  /// The finger swiping from the thrower's edge (court coordinates).
  ({int pointer, Offset down, Offset at})? _aim;
  ({PlechovkyAction action, Seat seat})? _hint;
  String? _toast;

  /// The running ball has come to rest (its notice is shown).
  bool _rested = false;
  Timer? _hintTimer, _toastTimer;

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
    final can = await skin.image('props.can');
    final ball = await skin.image('props.ball');
    if (!mounted) return;
    setState(() {
      _canImage = can;
      _ballImage = ball;
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init({...plechovkyConfigJson(_g), 'targetScale': _targetScale}, roundSeed);
    _anim = null;
    _aim = null;
    _hint = null;
    _toast = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['plechovky']!, PlechovkyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    _court.value = _courtFor(phys(Seat.a));
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, sport): the helped seat throws a bigger ball (rules `targetScale`, per mille of `ballR`) ...
  Map<String, int> get _targetScale => {
    for (final s in Seat.values) s.id: (_s.tuning.handicap.sport.targetScale[handicapEdge(phys(s))] * 1000).round(),
  };

  /// ... and sees a longer arrow.
  double _aimScale(Seat rulesSeat) => _s.tuning.handicap.sport.aimScale[handicapEdge(phys(rulesSeat))];

  TutorialRun<PlechovkyState, PlechovkyAction>? _tut;
  bool _tutorialSeen = false;

  /// After the tutorial's ball: what comes next (the step's own flow, not the game's).
  VoidCallback? _tutorialThen;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _show(before, a, tut.state, then: () {});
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
      _aim = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialThen = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// The player's ball in the tutorial: played when the step accepts it, otherwise nothing changes (8.1).
  void _tutorialThrow(PlechovkyAction a) {
    final tut = _tut!;
    final before = tut.state;
    if (!tut.tryMove(a)) {
      _s.sound.play('flip');
      return;
    }
    _show(before, a, tut.state, then: () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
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

  /// The field turns to the thrower only when two people sit face to face (solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _anim != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || _anim != null || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      final prev = _st;
      _st = _rules.apply(prev, const PlechovkyAction.timeout());
      widget.onState?.call(_st);
      shellEvents(_rules.events(prev, const PlechovkyAction.timeout(), _st));
      afterMove();
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _throw(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    }, also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})]);
  }

  void _throw(PlechovkyAction a) {
    final before = _st;
    final next = _rules.apply(before, a);
    shellEvents(_rules.events(before, a, next));
    _show(before, a, next);
  }

  /// Plays the ball [a] from [before] with the state already [next]; [then] replaces the game flow (tutorial).
  void _show(PlechovkyState before, PlechovkyAction a, PlechovkyState next, {VoidCallback? then}) {
    final steps = <List<_Pos>>[];
    final out = _rules.simulate(
      before,
      a,
      onStep: (bodies) => steps.add([for (final b in bodies) (x: b.x, y: b.y, on: b.on)]),
    );
    _tutorialThen = then;
    _st = next;
    widget.onState?.call(_st);
    _s.sound.play('place');
    seesaw.swingTo(null);
    _rested = false;
    setState(() {
      _hint = null;
      _aim = null;
      _anim = (before: before, steps: steps, after: out.cans, t0: _frame.value);
    });
  }

  /// Steps shown so far of the running ball (`steps_per_frame` at 60 frames a second).
  int _shownSteps(double now) => ((now - _anim!.t0) * _g.stepsPerFrame * 60).floor();

  void _onFrame(Duration d) {
    _frame.value = d.inMicroseconds / 1e6;
    final a = _anim;
    if (a == null) return;
    final shown = _shownSteps(_frame.value);
    final hold = _st.last.points >= 0 || _st.over ? _g.holdMs / 1000 * _g.stepsPerFrame * 60 : 0;
    if (shown >= a.steps.length && !_rested) {
      _rested = true;
      _landed();
    }
    if (shown < a.steps.length + hold) return;
    setState(() => _anim = null);
    final then = _tutorialThen;
    if (then != null) {
      _tutorialThen = null;
      then();
      return;
    }
    afterMove();
  }

  /// The ball came to rest: a sound and a notice in both aprons.
  void _landed() {
    final l = _st.last;
    _s.sound.play(l.down.isEmpty ? 'flip' : 'capture');
    final text = l.cleared
        ? tr(locale, MessageKey.plechovkyClear, {'bonus': _st.config.clearBonus[_anim!.before.balls]})
        : l.points >= 0
        ? tr(locale, MessageKey.plechovkyPoints, {'p': l.points})
        : l.down.isEmpty
        ? tr(locale, MessageKey.plechovkyMiss)
        : tr(locale, MessageKey.plechovkyDown, {'n': l.down.length});
    _toastTimer?.cancel();
    _toastTimer = Timer(Duration(milliseconds: _g.toastMs), () => mounted ? setState(() => _toast = null) : null);
    setState(() => _toast = text);
  }

  void _onTable(SeatPointer p, _Field f) {
    if (_physToMove != p.seat || _busy) return;
    final at = f.court(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        if (_aim == null && at.dy >= f.size.height * (1 - _g.throwZone)) {
          setState(() => _aim = (pointer: p.pointer, down: at, at: at));
        }
      case PointerPhase.move:
        if (_aim?.pointer == p.pointer) setState(() => _aim = (pointer: p.pointer, down: _aim!.down, at: at));
      case PointerPhase.up:
        final a = _aim;
        if (a == null || a.pointer != p.pointer) return;
        final action = _fromSwipe(f, a.down, at);
        setState(() => _aim = null);
        if (action == null || !_rules.isLegal(_st, _st.turn, action)) return;
        if (_tut != null) {
          if (_tut!.waitsForPlayer) _tutorialThrow(action);
        } else {
          _throw(action);
        }
      case PointerPhase.cancel:
        if (_aim?.pointer == p.pointer) setState(() => _aim = null);
    }
  }

  /// The swipe: where it starts is the release point, its direction the angle, its length the power.
  PlechovkyAction? _fromSwipe(_Field f, Offset down, Offset at) {
    final c = _st.config;
    final dx = at.dx - down.dx, ahead = down.dy - at.dy;
    if (ahead <= 0) return null;
    final power = dragPower(dx, ahead, f.size.height * _g.dragFullShare);
    if (power == 0) return null;
    final deg = (math.atan2(dx, ahead) * 180 / math.pi).round().clamp(-c.maxAngle, c.maxAngle);
    final x = f.view.toWorld(down).x.round().clamp(c.laneX[0], c.laneX[1]);
    return PlechovkyAction(_st.turn, x, deg, power);
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed, seat));
    final key = hintKey(_rules.explain(_st, a));
    guideSpeak(key);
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
              builder: (context, _) => CustomPaint(size: size, painter: _FieldPainter(this, _fieldOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _fieldOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Field _fieldOf(Size size) => _Field(
    size,
    _st.config,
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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final seat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final shown = _anim?.before ?? _st;
    final c = shown.config;
    final line = tr(locale, MessageKey.plechovkyRound, {
      'n': math.min(shown.round, c.rounds),
      'of': c.rounds,
      'b': math.min(shown.balls + 1, c.balls),
      'balls': c.balls,
    });
    final first = toMove && !isGuide(p) && shown.round == 1 && shown.balls == 0;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${shown.total(seat)}',
        toMove: toMove,
        notice:
            _toast ??
            (_hint?.seat == p
                ? tr(locale, hintKey(_rules.explain(_st, _hint!.action)))
                : (first ? tr(locale, MessageKey.plechovkyAim) : line)),
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && !_busy ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
