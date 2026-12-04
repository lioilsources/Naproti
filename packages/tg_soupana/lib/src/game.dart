import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'config.dart';
import 'rules.dart';
import 'slide.dart';

part 'field.dart';

/// Šoupaná at the table (specs/games/soupana.md v1): the target sits in the middle of a field symmetric about it,
/// each seat slides its stones from its own edge by dragging towards the middle. The throw plays out step by step;
/// the table tilts to the next thrower only after every stone has stopped (4.8).
class SoupanaGame extends StatefulWidget {
  const SoupanaGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(SoupanaState state)? onState;

  @override
  State<SoupanaGame> createState() => _SoupanaGameState();
}

/// A stone drawn during playback (field units, rules frame).
typedef _Shown = ({int x, int y, Seat seat});

/// A drag of the seat to move, in field units: where it went down and where it is now.
typedef _Drag = ({int pointer, Offset down, Offset now});

class _SoupanaGameState extends State<SoupanaGame> with TickerProviderStateMixin, TableShell<SoupanaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesSoupana get _g => _s.tuning.games.soupana;

  final _rules = SoupanaRules();
  late SoupanaState _st;
  late final FramePlayback _playback = FramePlayback(this, () => paused);
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Stones while a throw plays out or a scored end is shown; null = draw the state.
  List<_Shown>? _shown;
  _Drag? _drag;

  /// The guide's suggestion for the physical seat (rules action and its text).
  ({Seat seat, SoupanaAction action, String text})? _hint;

  /// The last end's notice for both aprons while its stones are still shown.
  String? _endNote;
  Timer? _hintTimer, _endTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init(soupanaConfigJson(_g), roundSeed);
    resetShell(first: first);
    _playback.cancel();
    _endTimer?.cancel();
    _shown = null;
    _drag = null;
    _hint = null;
    _endNote = null;
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _playback.cancel();
    _hintTimer?.cancel();
    _endTimer?.cancel();
    _frame.dispose();
    super.dispose();
  }

  SoupanaConfig get _c => _st.config;
  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _playback.playing || _endNote != null || seesaw.swinging;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const SoupanaAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(SoupanaAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    widget.onState?.call(_st);
    _hintTimer?.cancel();
    _hint = null;
    _drag = null;
    final by = a.by;
    if (by == null) {
      setState(() {});
      afterMove();
      return;
    }
    _s.sound.play('place');
    // Record the throw's frames; the table stays where it is until every stone stops (4.8).
    final seats = [for (final st in prev.stones) st.seat, by];
    final frames = <List<_Shown>>[];
    var step = 0;
    final out = slide(
      prev.config,
      prev.stones,
      by,
      prev.thrown,
      a.angle,
      a.power,
      onStep: (bodies) {
        if (++step % _g.stepsPerFrame != 0) return;
        frames.add([
          for (var i = 0; i < bodies.length; i++)
            if (bodies[i].on) (x: bodies[i].x, y: bodies[i].y, seat: seats[i]),
        ]);
      },
    );
    final knocked = prev.stones.any((st) => st.seat != by && out.out.contains(st.id));
    setState(() => _shown = [for (final st in prev.stones) (x: st.x, y: st.y, seat: st.seat)]);
    _playback.play<List<_Shown>>(
      frames,
      (f) {
        _shown = f;
        _frame.value++;
      },
      () {
        if (!mounted) return;
        if (knocked) _s.sound.play('capture');
        final last = [for (final st in out.stones) (x: st.x, y: st.y, seat: st.seat)];
        if (_st.ends.length > prev.ends.length) {
          _showEnd(last, endScore(prev.config, out.stones));
        } else {
          setState(() => _shown = null);
          afterMove();
        }
      },
    );
  }

  /// The finished end stays on the field with its points for `end_show_ms`, then the next end starts.
  void _showEnd(List<_Shown> last, ({Seat seat, int n, List<int> ids})? e) {
    if (e != null) _s.sound.play('goal');
    setState(() {
      _shown = last;
      _endNote = e == null ? tr(locale, MessageKey.soupanaBlank) : tr(locale, MessageKey.soupanaPoint, {'n': e.n});
    });
    _endTimer?.cancel();
    _endTimer = Timer(Duration(milliseconds: _g.endShowMs), () {
      if (!mounted) return;
      setState(() {
        _shown = null;
        _endNote = null;
      });
      afterMove();
    });
  }

  /// The throw of a drag: direction in the thrower's frame (slope in per mille) and power; null = no throw.
  SoupanaAction? _throwOf(_Drag d, Seat rulesSeat, _Field f) {
    final v = d.now - d.down;
    final fwd = rulesSeat == Seat.a ? 1 : -1;
    final ahead = v.dy * fwd, side = v.dx * fwd;
    if (ahead <= 0) return null;
    final px = v * f.view.k;
    final power = dragPower(px.dx, px.dy, f.size.height * _g.dragFullShare, minPx: _g.dragMinDp);
    if (power <= 0) return null;
    final angle = (side * 1000 / ahead).round().clamp(-_c.angleMax, _c.angleMax);
    return SoupanaAction(rulesSeat, angle, power);
  }

  void _onTable(SeatPointer p, _Field f) {
    if (!playing || _busy || isGuide(p.seat) || _physToMove != p.seat) return;
    final at = f.toField(p.local);
    final d = _drag;
    switch (p.phase) {
      case PointerPhase.down:
        if (d == null) setState(() => _drag = (pointer: p.pointer, down: at, now: at));
      case PointerPhase.move:
        if (d == null || d.pointer != p.pointer) return;
        setState(() => _drag = (pointer: d.pointer, down: d.down, now: at));
      case PointerPhase.up:
        if (d == null || d.pointer != p.pointer) return;
        final a = _throwOf((pointer: d.pointer, down: d.down, now: at), _st.turn, f);
        setState(() => _drag = null);
        if (a != null) _apply(a);
      case PointerPhase.cancel:
        if (d != null && d.pointer == p.pointer) setState(() => _drag = null);
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final round = _st.round * 16 + _st.thrown;
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ round, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (seat: p, action: a, text: tr(locale, key)));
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
            aspect: _g.fieldW / _g.fieldH,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 12,
                  deg: t.tilt.deg,
                  camera: t.tilt.camera,
                  minDp: t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _FieldPainter(this, _fieldOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy),
              onTable: (p) => _onTable(p, _fieldOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Field _fieldOf(Size size) => _Field(
    size,
    _g,
    projection: TableProjection(size, deg: seesaw.deg, camera: tableTuning.tilt.camera),
    flip: flip,
  );

  String get _roundNote => _st.round > _g.rounds
      ? tr(locale, MessageKey.soupanaExtra)
      : tr(locale, MessageKey.soupanaEnd, {'n': _st.round, 'of': _g.rounds});

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final String notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_endNote != null) {
      notice = _endNote!;
    } else if (toMove && !isGuide(p) && _st.round == 1 && _st.thrown < 2) {
      notice = tr(locale, MessageKey.soupanaAim);
    } else {
      notice = '$_roundNote · ${tr(locale, MessageKey.soupanaStones, {'n': math.max(0, _st.left(rulesSeat))})}';
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.pts(rulesSeat)}',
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
