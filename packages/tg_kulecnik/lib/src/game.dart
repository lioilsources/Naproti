import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

part 'table_painter.dart';

/// Kulečník at the table (specs/games/kulecnik.md v2): the table seen from above stays put (rules A breaks from
/// A's edge), the seat to move drags on it to aim and set the power, the shot plays out step by step and only
/// then the table tilts to the next seat.
class KulecnikGame extends StatefulWidget {
  const KulecnikGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.junior = false,
    this.skin,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KulecnikV2State state)? onState;

  /// Junior variant: four balls per group (`junior_removed`, spec "Config").
  final bool junior;

  /// The world's art (felt, rail, pockets, balls, cue); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<KulecnikGame> createState() => _KulecnikGameState();
}

/// A drag of the seat to move, in flat rules-world units (A's frame).
typedef _Drag = ({int pointer, Offset start, Offset now, int power});

class _KulecnikGameState extends State<KulecnikGame> with TickerProviderStateMixin, TableShell<KulecnikGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKulecnik get _g => _s.tuning.games.kulecnik;

  final _rules = KulecnikTable();
  late KulecnikV2State _st;
  late final FramePlayback _playback = FramePlayback(this, () => paused);
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Balls while a shot plays out; null = draw the state.
  List<Ball>? _shown;
  _Drag? _drag;
  ({int x, int y, Seat seat, String text})? _hint;
  bool _foul = false;
  Timer? _hintTimer, _foulTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
    _loadSkin();
  }

  ui.Image? _felt, _railArt, _pocketArt, _cueArt;

  /// Ball pictures by number (0 = the cue ball); null draws the ball by code.
  final List<ui.Image?> _ballArt = List.filled(16, null);

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_felt, _railArt, _pocketArt, _cueArt, ..._ballArt].whereType<ui.Image>().length;

  /// Felt, rail, pockets, the balls (`props.pool_cue_ball`, `props.pool_1` … `props.pool_15`) and the cue
  /// (`props.pool_cue`, drawn horizontally with its tip on the right), decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final felt = await skin.image('board.table');
    final rail = await skin.image('board.edge');
    final pocket = await skin.image('board.pit');
    final cue = await skin.image('props.pool_cue');
    final balls = [for (var n = 0; n < 16; n++) await skin.image(n == 0 ? 'props.pool_cue_ball' : 'props.pool_$n')];
    if (!mounted) return;
    setState(() {
      _felt = felt;
      _railArt = rail;
      _pocketArt = pocket;
      _cueArt = cue;
      _ballArt.setAll(0, balls);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // Fér hra (8.4): the helped seat's shots fall into bigger pockets (per mille of `pockets`).
    _st = _rules.init(
      kulecnikConfigJson(
        _g,
        junior: widget.junior,
        pocketPmA: (1000 * _targetScale(phys(Seat.a))).round(),
        pocketPmB: (1000 * _targetScale(phys(Seat.b))).round(),
      ),
      roundSeed,
    );
    _playback.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _foul = false;
    _tutTry = false;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['kulecnik']!, KulecnikTutorial(_rules, kulecnikTutorialConfig(_g)), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, `handicap.flick`): aim line length and pocket size of a physical seat.
  double _aimScale(Seat p) => _s.tuning.handicap.flick.aimScale[handicapEdge(p)];
  double _targetScale(Seat p) => _s.tuning.handicap.flick.targetScale[handicapEdge(p)];

  TutorialRun<KulecnikV2State, KulecnikV2Action>? _tut;
  bool _tutorialSeen = false;

  /// True while the player's tutorial shot plays out (the next step follows when the balls stop).
  bool _tutTry = false;

  /// Plays the guide's demo shot of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final prev = tut.state;
      final a = tut.playDemo();
      _play(prev, tut.state, a);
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
      _foul = false;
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
    _playback.cancel();
    _hintTimer?.cancel();
    _foulTimer?.cancel();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _playback.playing || seesaw.swinging;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const KulecnikV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(KulecnikV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    shellEvents(_rules.events(prev, a, _st));
    if (!a.isShot) {
      widget.onState?.call(_st);
      _hint = null;
      _drag = null;
      afterMove();
      return;
    }
    _play(prev, _st, a);
  }

  /// Plays a shot from [prev] to [next] step by step, then goes on (the next turn, or the tutorial).
  void _play(KulecnikV2State prev, KulecnikV2State next, KulecnikV2Action a) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    _drag = null;
    _s.sound.play('place');
    final frames = <List<Ball>>[];
    var step = 0;
    simulateShot(
      prev.config.shotConfig(a.by!),
      prev.balls,
      a.x,
      a.y,
      a.power,
      onStep: (bodies) {
        if (++step % _g.stepsPerFrame == 0) frames.add([for (final b in bodies) Ball(b.x, b.y, b.on)]);
      },
    );
    if (_st.inner.last.pots.any((n) => n != 0)) _s.sound.play('capture');
    setState(() => _shown = prev.balls);
    _playback.play<List<Ball>>(
      frames,
      (f) {
        _shown = f;
        _frame.value++;
      },
      () {
        if (!mounted) return;
        setState(() {
          _shown = null;
          _foul = _st.inner.last.foul && !_st.over;
        });
        _foulTimer?.cancel();
        if (_foul) {
          _foulTimer = Timer(
            Duration(milliseconds: _g.foulToastMs),
            () => mounted ? setState(() => _foul = false) : null,
          );
        }
        if (_tut != null) {
          // The tutorial: praise follows the player's shot; the guide's demo waits for "next".
          if (_tutTry) {
            _tutTry = false;
            Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
          }
          return;
        }
        afterMove();
      },
    );
  }

  /// Flat table box → rules world (A's frame); the table turns 180° when rules A sits at the top.
  WorldView _world(Size size) {
    final r = _rail.toDouble();
    return WorldView.fit(size, -r, -r, _g.tableW + r, _g.tableH + r);
  }

  int get _rail => 2 * _g.ballR;

  TableProjection _projection(Size size) => TableProjection(size, deg: seesaw.deg, camera: tableTuning.tilt.camera);

  Offset _toWorld(Offset local, Size size) {
    var p = _projection(size).toBoard(local);
    if (flip) p = Offset(size.width - p.dx, size.height - p.dy);
    final w = _world(size).toWorld(p);
    return Offset(w.x, w.y);
  }

  void _onTable(SeatPointer p, Size size) {
    final tut = _tut;
    if (tut != null && (!tut.waitsForPlayer || _tutTry || p.seat != Seat.a)) return;
    if (!playing || _busy || _physToMove != p.seat || (tut == null && isGuide(p.seat))) return;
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
        final aim = _aimOf(d);
        setState(() => _drag = null);
        if (d.power == 0 || aim == null) return;
        final a = KulecnikV2Action.shot(_st.turn, aim.x, aim.y, d.power);
        if (tut != null) {
          final prev = _st;
          if (tut.tryMove(a)) {
            _tutTry = true;
            _play(prev, tut.state, a);
          }
          return;
        }
        _apply(a);
      case PointerPhase.cancel:
        if (d != null && d.pointer == p.pointer) setState(() => _drag = null);
    }
  }

  /// Drag length in flat table pixels → power 1–100 (0 = too short to shoot).
  int _power(Offset start, Offset now, Size size) {
    final k = _world(size).k;
    final v = (now - start) * k;
    return dragPower(v.dx, v.dy, size.height * _g.dragFullShare, minPx: _g.dragMinDp);
  }

  /// The aim point `guide_len` from the cue ball in the drag direction; null when the drag has no direction.
  ({int x, int y})? _aimOf(_Drag d) {
    final v = d.now - d.start;
    final len = v.distance;
    if (len < 1e-6) return null;
    final cue = _st.balls[0];
    final x = cue.x + (v.dx / len * _g.guideLen).round(), y = cue.y + (v.dy / len * _g.guideLen).round();
    return x == cue.x && y == cue.y ? null : (x: x, y: y);
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.shots, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (x: a.x, y: a.y, seat: p, text: tr(locale, key)));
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
            aspect: (_g.tableW + 2 * r) / (_g.tableH + 2 * r),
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
              builder: (context, _) => CustomPaint(size: size, painter: _TablePainter(this, size)),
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

  MessageKey _groupKey(Seat rulesSeat) => switch (_st.groupOf(rulesSeat)) {
    'solid' => MessageKey.kulecnikSolids,
    'stripe' => MessageKey.kulecnikStripes,
    _ => MessageKey.kulecnikOpen,
  };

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
          onNext: !_busy && !_tutTry && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final String notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_foul) {
      notice = tr(locale, MessageKey.kulecnikFoul);
    } else if (toMove && _st.shots == 0 && !isGuide(p)) {
      notice = tr(locale, MessageKey.kulecnikAim);
    } else {
      notice = tr(locale, _groupKey(rulesSeat));
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.potted(rulesSeat)}',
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
