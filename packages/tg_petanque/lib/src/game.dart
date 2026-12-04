import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'field.dart';
import 'rules.dart';

part 'field_painter.dart';

/// Pétanque at the table (specs/games/petanque.md v1): the field is symmetric around the centre and stays put,
/// the seat to throw drags from its own edge towards the jack (direction and power), the throw plays out step by
/// step and only when everything rests does the table tilt to the next thrower.
class PetanqueGame extends StatefulWidget {
  const PetanqueGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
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

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init(petanqueConfigJson(_g), roundSeed);
    resetShell(first: first);
    _playback.cancel();
    _roundTimer?.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _roundEnd = null;
    widget.onState?.call(_st);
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
    if (!mounted || finishIfOver(_st.over)) return;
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
    _st = _rules.apply(prev, a);
    widget.onState?.call(_st);
    _hint = null;
    _drag = null;
    if (!a.isThrow) {
      afterMove();
      return;
    }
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
        if (!mounted) return;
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
        if (d.power > 0 && angle != null) _apply(PetanqueAction(_st.turn, angle, d.power));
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
      final h = holder(_st.balls, _st.jack);
      if (h != null && !toMove) return tr(locale, h == rulesSeat ? MessageKey.petanqueMine : MessageKey.petanqueTheirs);
    }
    return tr(locale, MessageKey.petanqueBalls, {'n': _st.left(rulesSeat), 'r': _st.round});
  }

  Widget _apron(Seat p) {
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
