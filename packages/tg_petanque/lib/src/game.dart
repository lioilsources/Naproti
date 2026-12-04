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

import 'field.dart';
import 'rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

part 'field_painter.dart';

/// Pétanque at the table (specs/games/petanque.md v2): the field is symmetric around the centre and stays put,
/// the seat to throw drags from its own edge towards the jack (direction and power), the throw plays out step by
/// step and only when everything rests does the table tilt to the next thrower.
class PetanqueGame extends StatefulWidget {
  const PetanqueGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (board frame, balls, jack, the thrower); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(PetanqueState state)? onState;

  @override
  State<PetanqueGame> createState() => _PetanqueGameState();
}

/// A drag of the seat to move, in flat rules-world units (A's frame).
typedef _Drag = ({int pointer, Offset start, Offset now, int power});

/// What the field shows instead of the state: a throw playing out or a finished round.
typedef _Shown = ({Pt jack, List<PBall> balls});

class _PetanqueGameState extends State<PetanqueGame> with TickerProviderStateMixin, TableShell<PetanqueGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPetanque get _g => _s.tuning.games.petanque;

  final _rules = PetanqueRules();
  late PetanqueState _st;
  late final FramePlayback _playback = FramePlayback(this, () => paused);
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  _Shown? _shown;
  _Drag? _drag;

  /// The finished round shown on the field (null when none).
  PetanqueRound? _roundEnd;
  ({int angle, Seat seat, String text})? _hint;
  Timer? _hintTimer, _roundTimer;

  /// World art (specs/pack.md): the board frame, the balls (stones), the jack (marble) and each team's thrower.
  ui.Image? _edgeImg, _stoneImg, _jackImg;
  final Map<int, SpriteSheet> _throwers = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_edgeImg, _stoneImg, _jackImg].nonNulls.length + _throwers.length;

  /// The thrower's role in the world's cast.
  static const _throwerRole = Role.sage;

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
    final stone = await skin.image('props.stone');
    final jack = await skin.image('props.marble');
    final throwers = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, _throwerRole);
      if (sheet != null) throwers[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _edgeImg = edge;
      _stoneImg = stone;
      _jackImg = jack;
      _throwers.addAll(throwers);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init({...petanqueConfigJson(_g), 'targetScale': _targetScale}, roundSeed);
    _playback.cancel();
    _roundTimer?.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _roundEnd = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['petanque']!, PetanqueTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, flick): the helped seat's jack zone is bigger (rules `targetScale`, per mille) ...
  Map<String, int> get _targetScale => {
    for (final s in Seat.values) s.id: (_s.tuning.handicap.flick.targetScale[handicapEdge(phys(s))] * 1000).round(),
  };

  /// ... and its aim line longer.
  double _aimScale(Seat rulesSeat) => _s.tuning.handicap.flick.aimScale[handicapEdge(phys(rulesSeat))];

  TutorialRun<PetanqueState, PetanqueAction>? _tut;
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

  /// The player's throw in the tutorial: played when the step accepts it, otherwise nothing changes (8.1).
  void _tutorialThrow(PetanqueAction a) {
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
    _roundTimer?.cancel();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _playback.playing || seesaw.swinging || _roundEnd != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PetanqueAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(PetanqueAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    _hint = null;
    _drag = null;
    if (!a.isThrow) {
      _st = next;
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _play(prev, a, next, () {
      final ended = _st.lastRound != prev.lastRound;
      setState(() {
        _shown = ended && !_st.over ? (jack: _st.lastRound!.jack, balls: _st.lastRound!.balls) : null;
        _roundEnd = ended ? _st.lastRound : null;
      });
      if (!ended) {
        afterMove();
        return;
      }
      if ((_st.lastRound!.points) > 0) _s.sound.play('goal');
      _roundTimer?.cancel();
      _roundTimer = Timer(Duration(milliseconds: _g.roundPauseMs), () {
        if (!mounted) return;
        setState(() {
          _shown = null;
          _roundEnd = null;
        });
        afterMove();
      });
    });
  }

  /// Plays the throw [a] from [prev] step by step, then [then] with the state already [next].
  void _play(PetanqueState prev, PetanqueAction a, PetanqueState next, VoidCallback then) {
    _st = next;
    widget.onState?.call(_st);
    _s.sound.play('place');
    final frames = <_Shown>[];
    var step = 0;
    final c = prev.config;
    simulateThrow(
      c,
      prev.jack,
      prev.balls,
      a.by!,
      a.angle,
      a.power,
      onStep: (bodies) {
        if (++step % _g.stepsPerFrame != 0) return;
        frames.add((
          jack: (x: bodies[0].x, y: bodies[0].y),
          balls: [
            for (var i = 1; i < bodies.length; i++)
              PBall(i <= prev.balls.length ? prev.balls[i - 1].by : a.by!, bodies[i].x, bodies[i].y),
          ],
        ));
      },
    );
    setState(
      () => _shown = (jack: prev.jack, balls: [...prev.balls, PBall(a.by!, c.start(a.by!).x, c.start(a.by!).y)]),
    );
    _playback.play<_Shown>(
      frames,
      (f) {
        _shown = f;
        _frame.value++;
      },
      () {
        if (mounted) then();
      },
    );
  }

  /// Flat table box → rules world (A's frame); the field turns 180° when rules A sits at the top.
  WorldView _world(Size size) {
    final r = _rail.toDouble();
    return WorldView.fit(size, -r, -r, _g.fieldW + r, _g.fieldH + r);
  }

  int get _rail => _g.ballR;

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
        if (d == null) setState(() => _drag = (pointer: p.pointer, start: at, now: at, power: 0));
      case PointerPhase.move:
        if (d == null || d.pointer != p.pointer) return;
        setState(() => _drag = (pointer: d.pointer, start: d.start, now: at, power: _power(d.start, at, size)));
      case PointerPhase.up:
        if (d == null || d.pointer != p.pointer) return;
        final angle = _angleOf(d);
        setState(() => _drag = null);
        if (d.power <= 0 || angle == null) return;
        final a = PetanqueAction(_st.turn, angle, d.power);
        if (_tut != null) {
          if (_tut!.waitsForPlayer) _tutorialThrow(a);
        } else {
          _apply(a);
        }
      case PointerPhase.cancel:
        if (d != null && d.pointer == p.pointer) setState(() => _drag = null);
    }
  }

  /// Drag length in flat table pixels → power 1–100 (0 = too short to throw).
  int _power(Offset start, Offset now, Size size) {
    final v = (now - start) * _world(size).k;
    return dragPower(v.dx, v.dy, size.height * _g.dragFullShare, minPx: _g.dragMinDp);
  }

  /// The throw angle of a drag in the thrower's frame; null when it does not point away from the own edge.
  int? _angleOf(_Drag d) {
    final f = _st.turn == Seat.a ? 1.0 : -1.0;
    final v = (d.now - d.start) * f;
    if (v.dy <= 1e-6) return null;
    final a = (v.dx * 1000 / v.dy).round();
    return math.max(-_g.angleMax, math.min(_g.angleMax, a));
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.throws, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (angle: a.angle, seat: p, text: tr(locale, key)));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final t = tableTuning;
    final r = _rail;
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
            aspect: (_g.fieldW + 2 * r) / (_g.fieldH + 2 * r),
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
              builder: (context, _) => CustomPaint(size: size, painter: _FieldPainter(this, size)),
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

  String _notice(Seat p, Seat rulesSeat, bool toMove) {
    final end = _roundEnd;
    if (_hint != null && _hint!.seat == p) return _hint!.text;
    if (end != null) {
      if (end.winner == null) return tr(locale, MessageKey.petanqueRoundTie);
      final key = end.winner == rulesSeat ? MessageKey.petanqueRoundWon : MessageKey.petanqueRoundLost;
      return tr(locale, key, {'n': end.points});
    }
    if (toMove && _st.throws == 0 && !isGuide(p)) return tr(locale, MessageKey.petanqueAim);
    if (!_busy) {
      final h = holder(_st.config, _st.balls, _st.jack);
      if (h != null && !toMove) return tr(locale, h == rulesSeat ? MessageKey.petanqueMine : MessageKey.petanqueTheirs);
    }
    return tr(locale, MessageKey.petanqueBalls, {'n': _st.left(rulesSeat), 'r': _st.round});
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
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.score(rulesSeat)}',
        toMove: toMove,
        notice: _notice(p, rulesSeat, toMove),
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && !isGuide(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
