import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'pitch.dart';
import 'rules.dart';

part 'pitch_painter.dart';

/// Cvrnkací fotbal at the table (specs/games/knofliky.md v1): the pitch seen from above stays put (rules A defends
/// the goal at A's edge), the seat to move puts a finger on one of its buttons, pulls back and lets go; the flick
/// plays out step by step and only then the table tilts to the next seat (4.8).
class KnoflikyGame extends StatefulWidget {
  const KnoflikyGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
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

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init(knoflikyConfigJson(_g), roundSeed);
    resetShell(first: first);
    _playback.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _toast = null;
    widget.onState?.call(_st);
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
    if (!mounted || finishIfOver(_st.over)) return;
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
    if (a.by == null) {
      _st = _rules.apply(prev, a);
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    final frames = <List<P>>[];
    var step = 0;
    _rules.flick(
      prev,
      a,
      onStep: (bodies) {
        if (++step % _g.stepsPerFrame == 0) frames.add([for (final b in bodies) P(b.x, b.y)]);
      },
    );
    _st = _rules.apply(prev, a);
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
        if (a != null && _rules.isLegal(_st, _st.turn, a)) _apply(a);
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
