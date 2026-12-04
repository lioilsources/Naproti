import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'pitch.dart';
import 'rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

part 'pitch_painter.dart';

/// Cvrnkací fotbal at the table (specs/games/knofliky.md v2): the pitch seen from above stays put (rules A defends
/// the goal at A's edge), the seat to move puts a finger on one of its buttons, pulls back and lets go; the flick
/// plays out step by step and only then the table tilts to the next seat (4.8).
class KnoflikyGame extends StatefulWidget {
  const KnoflikyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (rim, ball, buttons, the players on them); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(KnoflikyState state)? onState;

  @override
  State<KnoflikyGame> createState() => _KnoflikyGameState();
}

/// A pull of the seat to move: its button and the finger, in flat rules-world units (A's frame).
typedef _Drag = ({int pointer, int piece, Offset now});

class _KnoflikyGameState extends State<KnoflikyGame> with TickerProviderStateMixin, TableShell<KnoflikyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKnofliky get _g => _s.tuning.games.knofliky;

  final _rules = KnoflikyRules();
  late KnoflikyState _st;
  late final FramePlayback _playback = FramePlayback(this, () => paused);
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Bodies while a flick plays out; null = draw the state.
  List<P>? _shown;
  _Drag? _drag;
  ({KnoflikyAction action, Seat seat, String text})? _hint;
  MessageKey? _toast;
  Timer? _hintTimer, _toastTimer;

  /// World art (specs/pack.md): the rim, the ball, the button face and a team figure on each button.
  ui.Image? _edgeImg, _ballImg, _buttonImg;
  final Map<(int, Role), SpriteSheet> _players = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_edgeImg, _ballImg, _buttonImg].nonNulls.length + _players.length;

  /// The roles of a team's three buttons in the world's cast.
  static const _roles = [Role.pawn, Role.runner, Role.heavy];

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final edge = await skin.image('board.edge');
    final ball = await skin.image('props.ball');
    final button = await skin.image('props.button');
    final players = <(int, Role), SpriteSheet>{};
    for (final team in [0, 1]) {
      for (final role in _roles) {
        final sheet = await skin.figure(team, role);
        if (sheet != null) players[(team, role)] = sheet;
      }
    }
    if (!mounted) return;
    setState(() {
      _edgeImg = edge;
      _ballImg = ball;
      _buttonImg = button;
      _players.addAll(players);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init({...knoflikyConfigJson(_g), 'targetScale': _targetScale}, roundSeed);
    _playback.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _toast = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['knofliky']!, KnoflikyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, flick): the goal the helped seat attacks is wider (rules `targetScale`, per mille of
  /// `goal_half`) ...
  Map<String, int> get _targetScale => {
    for (final s in Seat.values) s.id: (_s.tuning.handicap.flick.targetScale[handicapEdge(phys(s))] * 1000).round(),
  };

  /// ... and its aim line longer.
  double _aimScale(Seat rulesSeat) => _s.tuning.handicap.flick.aimScale[handicapEdge(phys(rulesSeat))];

  TutorialRun<KnoflikyState, KnoflikyAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _play(before, a, tut.state, () => setState(() => _shown = null));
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
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _playback.cancel();
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// The player's flick in the tutorial: played when the step accepts it, otherwise nothing changes (8.1).
  void _tutorialFlick(KnoflikyAction a) {
    final tut = _tut!;
    final before = tut.state;
    if (!tut.tryMove(a)) {
      _s.sound.play('flip');
      return;
    }
    _play(before, a, tut.state, () {
      setState(() => _shown = null);
      Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
    });
  }

  @override
  void dispose() {
    disposeShell();
    _playback.cancel();
    _hintTimer?.cancel();
    _toastTimer?.cancel();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _playback.playing || seesaw.swinging;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const KnoflikyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(KnoflikyAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _play(prev, a, next, () {
      final goal = _st.goal;
      if (goal != '') {
        _s.sound.play('goal');
        _toastTimer?.cancel();
        _toastTimer = Timer(Duration(milliseconds: _g.toastMs), () => mounted ? setState(() => _toast = null) : null);
      }
      setState(() {
        _shown = null;
        if (goal != '') _toast = goal == a.by!.id ? MessageKey.knoflikyGoal : MessageKey.knoflikyOwnGoal;
      });
      afterMove();
    });
  }

  /// Plays the flick [a] from [prev] step by step, then [then] with the state already [next].
  void _play(KnoflikyState prev, KnoflikyAction a, KnoflikyState next, VoidCallback then) {
    final frames = <List<P>>[];
    var step = 0;
    _rules.flick(
      prev,
      a,
      onStep: (bodies) {
        if (++step % _g.stepsPerFrame == 0) frames.add([for (final b in bodies) P(b.x, b.y)]);
      },
    );
    _st = next;
    widget.onState?.call(_st);
    _s.sound.play('place');
    seesaw.swingTo(null);
    setState(() {
      _hint = null;
      _drag = null;
      _shown = prev.bodies;
    });
    _playback.play<List<P>>(
      frames,
      (f) {
        _shown = f;
        _frame.value++;
      },
      () {
        if (!mounted) return;
        then();
      },
    );
  }

  int get _rail => _g.ballR;

  /// Flat table box → rules world (A's frame); the pitch turns 180° when rules A sits at the top.
  WorldView _world(Size size) {
    final r = _rail.toDouble(), d = _g.goalDepth.toDouble();
    return WorldView.fit(size, -r, -d - r, _g.w + r, _g.h + d + r);
  }

  TableProjection _projection(Size size) => TableProjection(size, deg: seesaw.deg, camera: tableTuning.tilt.camera);

  Offset _toWorld(Offset local, Size size) {
    var p = _projection(size).toBoard(local);
    if (flip) p = Offset(size.width - p.dx, size.height - p.dy);
    final w = _world(size).toWorld(p);
    return Offset(w.x, w.y);
  }

  void _onTable(SeatPointer p, Size size) {
    if (!playing || _busy || _physToMove != p.seat || isGuide(p.seat)) return;
    final at = _toWorld(p.local, size);
    final d = _drag;
    switch (p.phase) {
      case PointerPhase.down:
        if (d != null) return;
        final piece = _grab(at, size);
        if (piece != null) setState(() => _drag = (pointer: p.pointer, piece: piece, now: at));
      case PointerPhase.move:
        if (d == null || d.pointer != p.pointer) return;
        setState(() => _drag = (pointer: d.pointer, piece: d.piece, now: at));
      case PointerPhase.up:
        if (d == null || d.pointer != p.pointer) return;
        final a = _actionOf(d, size);
        setState(() => _drag = null);
        if (a == null || !_rules.isLegal(_st, _st.turn, a)) return;
        if (_tut != null) {
          if (_tut!.waitsForPlayer) _tutorialFlick(a);
        } else {
          _apply(a);
        }
      case PointerPhase.cancel:
        if (d != null && d.pointer == p.pointer) setState(() => _drag = null);
    }
  }

  /// The mover's button nearest to [at] within `grab_dp` of its edge, or null.
  int? _grab(Offset at, Size size) {
    final k = _world(size).k;
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < 3; i++) {
      final b = _st.bodies[bodyOf(_st.turn, i)];
      final dist = (Offset(b.x.toDouble(), b.y.toDouble()) - at).distance;
      if (dist < bestD && (dist - _g.buttonR) * k <= _g.grabDp) {
        best = i;
        bestD = dist;
      }
    }
    return best;
  }

  /// Pull back from the button: the flick goes the other way, the pull length is the power.
  ({double dx, double dy, int power})? _pull(_Drag d, Size size) {
    final b = _st.bodies[bodyOf(_st.turn, d.piece)];
    final dx = b.x - d.now.dx, dy = b.y - d.now.dy;
    final k = _world(size).k;
    final power = dragPower(dx * k, dy * k, size.height * _g.dragFullShare, minPx: _g.dragMinDp);
    return power == 0 ? null : (dx: dx, dy: dy, power: power);
  }

  KnoflikyAction? _actionOf(_Drag d, Size size) {
    final p = _pull(d, size);
    if (p == null) return null;
    final angle = (math.atan2(p.dy, p.dx) * 1800 / math.pi).round() % fullTurn;
    return KnoflikyAction(_st.turn, d.piece, angle, p.power);
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.flicks, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, seat: p, text: tr(locale, key)));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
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
            aspect: (_g.w + 2 * _rail) / (_g.h + 2 * (_g.goalDepth + _rail)),
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.width / 8,
                  deg: t.tilt.deg,
                  camera: t.tilt.camera,
                  minDp: t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _PitchPainter(this, size)),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy),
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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final String notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_toast != null) {
      notice = tr(locale, _toast!);
    } else if (toMove && _st.flicks < 2 && !isGuide(p)) {
      notice = tr(locale, MessageKey.knoflikyAim);
    } else {
      notice = tr(locale, MessageKey.knoflikyTo, {'n': _g.goals});
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.goalsOf(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && !isGuide(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
