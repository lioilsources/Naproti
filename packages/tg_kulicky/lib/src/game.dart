import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';

part 'field.dart';

/// Kuličky at the table (specs/games/kulicky.md v2): the hole sits in the middle of a field symmetric about it,
/// each seat flicks from its own edge by dragging towards the hole. The table tilts to the next shooter only after
/// the marble has stopped.
class KulickyGame extends StatefulWidget {
  const KulickyGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KulickyV2State state)? onState;

  @override
  State<KulickyGame> createState() => _KulickyGameState();
}

class _KulickyGameState extends State<KulickyGame> with TickerProviderStateMixin, TableShell<KulickyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKulicky get _g => _s.tuning.games.kulicky;
  String get _loc => locale;

  final _rules = KulickyTable();
  late KulickyV2State _st;
  late final AnimationController _roll;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// The marble rolling now (rules seat and its landing); null when everything lies still.
  ({Seat seat, KulickyShot shot})? _rolling;

  /// The aim of the finger on the table, in field mm (rules frame).
  ({int pointer, Offset down, Offset from, Offset to})? _drag;
  ({Seat seat, String text})? _hint;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _roll =
        AnimationController(
          vsync: this,
          duration: Duration(milliseconds: _g.rollMs),
        )..addStatusListener((s) {
          if (s == AnimationStatus.completed) _stopped();
        });
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // The guide sits at physical B; its rules seat depends on the draw and keeps GTT's AI scatter.
    final guide = _s.mode == SeatMode.solo ? rulesOf(Seat.b) : null;
    final rowA = guide == Seat.a ? _g.aiScatter : _g.scatter;
    final rowB = guide == Seat.b ? _g.aiScatter : _g.scatter;
    _st = _rules.start(kulickyConfigOf(_g, scatterA: rowA, scatterB: rowB), roundSeed);
    _roll.value = 0;
    _rolling = null;
    _drag = null;
    _hint = null;
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _roll.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _rolling != null;

  /// The scatter level of a seat's shots: the chosen level in solo (as in GTT), a fixed row for two people.
  int get _level => _s.mode == SeatMode.solo ? _s.aiLevel : _g.naprotiLevel;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const KulickyV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(KulickyV2Action a) {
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
    _s.sound.play('roll');
    // The table stays where it is while the marble rolls (4.8: TF tilts only after rest).
    setState(() => _rolling = (seat: by, shot: _st.shot(by)));
    _roll.forward(from: 0);
  }

  void _stopped() {
    final r = _rolling;
    if (!mounted || r == null) return;
    _s.sound.play(r.shot.inHole ? 'goal' : 'place');
    if (r.shot.inHole) {
      final p = phys(r.seat);
      _hintTimer?.cancel();
      _hint = (seat: p, text: tr(_loc, MessageKey.kulickyHole));
      _hintTimer = Timer(const Duration(seconds: 2), () => mounted ? setState(() => _hint = null) : null);
    }
    setState(() => _rolling = null);
    afterMove();
  }

  void _onTable(SeatPointer p, _Field f) {
    if (!playing || _busy || isGuide(p.seat) || _physToMove != p.seat) return;
    final d = _drag;
    switch (p.phase) {
      case PointerPhase.down:
        if (d != null) return;
        final from = f.start(rulesOf(p.seat));
        setState(() => _drag = (pointer: p.pointer, down: p.local, from: from, to: from));
      case PointerPhase.move:
        if (d == null || d.pointer != p.pointer) return;
        setState(() => _drag = (pointer: d.pointer, down: d.down, from: d.from, to: f.aim(d.from, d.down, p.local)));
      case PointerPhase.up:
        if (d == null || d.pointer != p.pointer) return;
        if ((p.local - d.down).distance < _g.minFlickPx) {
          setState(() => _drag = null);
          return;
        }
        final aim = f.aim(d.from, d.down, p.local);
        _apply(KulickyV2Action(rulesOf(p.seat), aim.dx.round(), aim.dy.round(), _level));
      case PointerPhase.cancel:
        if (d != null && d.pointer == p.pointer) setState(() => _drag = null);
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.round, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (seat: p, text: tr(_loc, key)));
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
              animation: Listenable.merge([seesaw, _roll]),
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
    _g,
    projection: TableProjection(size, deg: seesaw.deg, camera: tableTuning.tilt.camera),
    flip: flip,
  );

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : (toMove && !isGuide(p) ? tr(_loc, MessageKey.kulickyAim) : null);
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
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }

  /// Where a marble of [seat] is drawn now (field mm), or null when it is not on the field.
  ({Offset at, bool inHole})? _marble(Seat seat) {
    final r = _rolling;
    final shot = _st.shot(seat);
    final land = Offset(shot.x.toDouble(), shot.y.toDouble());
    if (r != null && r.seat == seat) {
      final from = Offset(0, seat == Seat.a ? -_g.startY.toDouble() : _g.startY.toDouble());
      final k = Curves.easeOutCubic.transform(_roll.value);
      return (at: Offset.lerp(from, land, k)!, inHole: _roll.value >= 1 && shot.inHole);
    }
    // Aiming: the marble sits at the seat's edge mark.
    if (_drag != null && _st.turn == seat) return (at: _drag!.from, inHole: false);
    // The last shots stay until the seat flicks again: A's shot of this round, both of the last round.
    final shown = seat == Seat.a ? (_st.turn == Seat.b || _st.round > 1) : (_st.turn == Seat.a && _st.round > 1);
    return shown ? (at: land, inHole: shot.inHole) : null;
  }

  /// The hint's aim line for the seat to move (from its edge to the hole).
  bool get _hintLine => _hint != null && _physToMove == _hint!.seat && !_busy;
}
