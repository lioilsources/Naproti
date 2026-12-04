import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_view.dart';

/// Rychlík at the table (specs/games/rychlik.md): both seats play at once from their open rows onto the two centre
/// piles. Drag a card onto a pile, or tap it (one fitting pile = played, two = selected, then tap a pile).
/// The table flips the side cards after `stall_ms` of nobody being able to play; in solo the guide acts
/// `ai_react_ms` after the last change.
class RychlikGame extends StatefulWidget {
  const RychlikGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;

  /// Called after every state change (tests and the Gallery).
  final void Function(RychlikState state)? onState;

  @override
  State<RychlikGame> createState() => _RychlikGameState();
}

class _Drag {
  _Drag(this.seat, this.slot, this.start) : at = start;

  final Seat seat;
  final int slot;
  final Offset start;
  Offset at;
  bool moved = false;
}

class _RychlikGameState extends State<RychlikGame> with TickerProviderStateMixin, TableShell<RychlikGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesRychlik get _g => _s.tuning.games.rychlik;

  final _rules = RychlikRules();
  late RychlikState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Play time in ms (paused time does not count); drives stall, guide and time cap.
  int _ms = 0;
  Duration _last = Duration.zero;
  int? _stallSince;
  int _aiAt = 0;

  final Map<int, _Drag> _drags = {};
  final Map<Seat, int> _selected = {};
  final Map<(Seat, int), int> _shaking = {};
  ({Seat seat, int slot, int pile})? _hint;
  ({Seat phys, String text})? _hintText;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker(_onFrame)..start();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init({
      'ranks': _g.ranks,
      'colors': _g.colors,
      'hand': _g.hand,
      'row': _g.row,
      'wrap': _g.wrap,
      'maxStalls': _g.maxStalls,
      'nearWin': _g.nearWin,
      'streak': _g.streak,
      'aiMissPct': _g.aiMissPct,
      'aiSmartFrom': _g.aiSmartFrom,
      'starMargin': _g.starMargin,
    }, roundSeed);
    _ms = 0;
    _stallSince = null;
    _aiAt = _react;
    _drags.clear();
    _selected.clear();
    _shaking.clear();
    _clearHint();
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  int get _react => _g.aiReactMs[_s.aiLevel - 1];

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _onFrame(Duration elapsed) {
    final dt = (elapsed - _last).inMilliseconds;
    _last = elapsed;
    if (!playing || _st.over) return;
    _ms += dt;
    if (_ms >= _g.timeCapS * 1000) {
      _apply(const RychlikAction.timeout());
      return;
    }
    if (_rules.stalled(_st)) {
      if (_stallSince == null) setState(() => _stallSince = _ms);
      if (_ms - _stallSince! >= _g.stallMs) {
        _stallSince = null;
        _apply(const RychlikAction.flip());
        if (_st.over) return;
      }
    } else {
      if (_stallSince != null) setState(() => _stallSince = null);
    }
    if (_s.mode == SeatMode.solo && _ms >= _aiAt) {
      final seat = rulesOf(Seat.b);
      final a = _rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!);
      _aiAt = _ms + _react;
      if (a.op == RychlikOp.play) _apply(a);
    }
    _frame.value++;
  }

  void _apply(RychlikAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    for (final e in _rules.events(prev, a, next)) {
      switch (e.type) {
        case GameEventType.moved:
          _s.sound.play('place');
        case GameEventType.blocked:
          _s.sound.play('flip');
        default:
      }
    }
    setState(() {
      _st = next;
      if (_hint != null && (a.op != RychlikOp.play || a.pile == _hint!.pile)) _clearHint();
      // A played or refilled place loses its selection; drags of other places keep going.
      if (a.op == RychlikOp.play) {
        if (_selected[a.by!] == a.slot) _selected.remove(a.by!);
        _drags.removeWhere((_, d) => d.seat == a.by && d.slot == a.slot);
      }
    });
    if (a.op == RychlikOp.play || a.op == RychlikOp.flip) _aiAt = _ms + _react;
    widget.onState?.call(_st);
    if (next.over) afterMove();
  }

  /// Plays [slot] of [seat] on [pile] when it still fits; otherwise the card shakes back (spec "Souběh").
  void _tryPlay(Seat seat, int slot, int pile) {
    final card = _st.rowOf(seat)[slot];
    if (card < 0) return;
    if (_st.config.fits(card, _st.top(pile))) {
      _apply(RychlikAction.play(seat, slot, pile));
    } else {
      _shake(seat, slot);
    }
  }

  void _shake(Seat seat, int slot) => setState(() => _shaking[(seat, slot)] = _ms);

  List<int> _fitting(Seat seat, int slot) {
    final card = _st.rowOf(seat)[slot];
    return [
      for (var p = 0; p < 2; p++)
        if (card >= 0 && _st.config.fits(card, _st.top(p))) p,
    ];
  }

  void _onTable(SeatPointer p, RychlikTable view) {
    if (!playing || _st.over || isGuide(p.seat)) return;
    final seat = rulesOf(p.seat);
    final at = flip ? Offset(view.size.width - p.local.dx, view.size.height - p.local.dy) : p.local;
    switch (p.phase) {
      case PointerPhase.down:
        final slot = view.slotAt(seat, at);
        if (slot >= 0 && _st.rowOf(seat)[slot] >= 0) {
          if (_drags.values.any((d) => d.seat == seat && d.slot == slot)) return;
          _drags[p.pointer] = _Drag(seat, slot, at);
          _frame.value++;
          return;
        }
        final pile = view.pileAt(at);
        final sel = _selected.remove(seat);
        if (pile >= 0 && sel != null) {
          _tryPlay(seat, sel, pile);
        } else {
          setState(() {});
        }
      case PointerPhase.move:
        final d = _drags[p.pointer];
        if (d == null) return;
        d.at = at;
        if ((at - d.start).distance > view.cardW * 0.3) d.moved = true;
        _frame.value++;
      case PointerPhase.up:
        final d = _drags.remove(p.pointer);
        if (d == null) return;
        final pile = view.pileAt(at);
        if (d.moved) {
          if (pile >= 0) _tryPlay(d.seat, d.slot, pile);
          setState(() {});
          return;
        }
        _tap(d.seat, d.slot);
      case PointerPhase.cancel:
        _drags.remove(p.pointer);
        _frame.value++;
    }
  }

  /// A tap on a card: one fitting pile plays it, two select it, none shakes it.
  void _tap(Seat seat, int slot) {
    final fit = _fitting(seat, slot);
    if (fit.length == 1) {
      _selected.remove(seat);
      _tryPlay(seat, slot, fit.single);
    } else if (fit.length == 2) {
      setState(() {
        if (_selected[seat] == slot) {
          _selected.remove(seat);
        } else {
          _selected[seat] = slot;
        }
      });
    } else {
      _selected.remove(seat);
      _shake(seat, slot);
    }
  }

  void _clearHint() {
    _hintTimer?.cancel();
    _hint = null;
    _hintText = null;
  }

  void _askHint(Seat phys) {
    if (!playing || !takeHint(phys, phys)) return;
    final seat = rulesOf(phys);
    final ai = seatAiPrng(_s.seed ^ (_st.plays[0] + _st.plays[1]), seat);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, ai);
    final key = a.op == RychlikOp.play ? hintKey(_rules.explain(_st, a)) : MessageKey.rychlikNothing;
    setState(() {
      _clearHint();
      if (a.op == RychlikOp.play) _hint = (seat: seat, slot: a.slot, pile: a.pile);
      _hintText = (phys: phys, text: tr(locale, key));
    });
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(_clearHint) : null);
  }

  Set<int> get _targets => {
    for (final e in _selected.entries) ..._fitting(e.key, e.value),
    for (final d in _drags.values) ..._fitting(d.seat, d.slot),
  };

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
            aspect: RychlikTable.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final view = RychlikTable(layout.table.size, places: _g.row);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) =>
                  CustomPaint(size: layout.table.size, painter: RychlikPainter(_scene(view), _frame)),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing
                  ? HalfTouch((local) => local.dy >= layout.table.height / 2 ? Seat.a : Seat.b)
                  : const TurnTouch(null),
              onTable: (p) => _onTable(p, view),
            ),
          );
        },
      ),
    );
  }

  RychlikScene _scene(RychlikTable view) => RychlikScene(
    state: _st,
    view: view,
    flip: flip,
    selected: Map.of(_selected),
    drags: [for (final d in _drags.values) (seat: d.seat, slot: d.slot, at: d.at)],
    shaking: Map.of(_shaking),
    targets: _targets,
    hint: _hint,
    now: _ms,
    bounceMs: _g.bounceMs,
  );

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final on = phase == TablePhase.play;
    String? notice;
    if (_hintText != null && _hintText!.phys == p) {
      notice = _hintText!.text;
    } else if (on && _stallSince != null) {
      notice = tr(locale, MessageKey.rychlikStall);
    } else if (on && _st.plays[0] + _st.plays[1] == 0) {
      notice = tr(locale, MessageKey.rychlikGo);
    } else if (on) {
      notice = tr(locale, MessageKey.rychlikLeft, {'n': _st.left(rulesSeat)});
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.left(rulesSeat)}',
        toMove: playing,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: on && !isGuide(p) ? () => _askHint(p) : null,
        onPause: on ? () => setPaused(true) : null,
      ),
    );
  }
}
