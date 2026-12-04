import 'dart:async';
import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'field.dart';
import 'painter.dart';
import 'rules.dart';

/// The rules config from the tuning (spec "Config"); [junior] picks the smaller grid, fewer marbles and buttons.
Map<String, Object?> kdodrivConfig(TuningGamesKdodriv g, {required bool junior}) => {
  'rounds': g.rounds,
  'extraRounds': g.extraRounds,
  'kinds': g.kinds,
  'waitMin': g.waitMin,
  'waitMax': g.waitMax,
  'goTicks': g.goTicks,
  'showTicks': g.showTicks,
  'cells': junior ? g.cellsJunior : g.cells,
  'animals': g.animals,
  'countMin': g.countMin,
  'countMax': junior ? g.countMaxJunior : g.countMax,
  'choices': junior ? g.choicesJunior : g.choices,
  'aiErrorPct': g.aiErrorPct,
  'starLead': g.starLead,
};

/// Kdo dřív at the table (specs/games/kdodriv.md): each seat has its own copy of the challenge in its half, turned
/// toward it; both tap at once. In solo the guide taps after its reaction time (and sometimes too early at a wake).
class KdodrivGame extends StatefulWidget {
  const KdodrivGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.skin,
    this.junior = false,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KdodrivState state)? onState;
  final Skin? skin;
  final bool junior;

  @override
  State<KdodrivGame> createState() => _KdodrivGameState();
}

class _KdodrivGameState extends State<KdodrivGame> with TickerProviderStateMixin, TableShell<KdodrivGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKdodriv get _g => _s.tuning.games.kdodriv;

  final _rules = KdodrivRules();
  late KdodrivState _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  final _sprites = FigureSprites.l0();
  late final _figures = FigurePainter(_sprites);
  late Map<Seat, Prng> _ai;
  late Prng _react;
  int? _aiDue, _aiKey;
  int _phaseMs = 0;

  /// A lit hint per physical seat: the round it was for and the pick.
  final Map<Seat, ({int round, int pick})> _hint = {};
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play,
      ticks: _ticks,
      frame: () => _frame.value++,
    );
    _start(first: true);
    _loadSkin();
  }

  /// The world's `pawn` of team A sleeps and wakes (on the farm the sheep); L0 code drawing otherwise.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final sheet = await skin.figure(0, Role.pawn);
    if (sheet == null || !mounted) return;
    setState(() => _figures.sheets[(0, Role.pawn)] = sheet);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init(kdodrivConfig(_g, junior: widget.junior), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _react = Prng(roundSeed ^ 0x6B44);
    _aiDue = null;
    _aiKey = null;
    _phaseMs = 0;
    _hint.clear();
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    _sprites.dispose();
    _hintTimer?.cancel();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(KdodrivAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    for (final e in _rules.events(prev, a, _st)) {
      if (e.type == GameEventType.scored && e.detail != 'gift') _s.sound.play('capture');
      if (e.type == GameEventType.mismatched) _s.sound.play('flip');
    }
    if (a.op != KdodrivOp.tick || prev.phase != _st.phase || prev.round != _st.round || _st.over) {
      _phaseMs = clock.elapsedMilliseconds;
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const KdodrivAction.timeout());
        break;
      }
      _apply(const KdodrivAction.tick(1));
      _guide();
    }
  }

  /// Solo: the guide plans its tap once per phase of a round (spec "AI") and taps when the time comes.
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    if (!_rules.canTap(_st, seat)) return;
    final key = _st.round * 2 + _st.phase;
    if (_aiKey != key) {
      _aiKey = key;
      _aiDue = _plan();
    }
    if (_aiDue == null || _st.tick < _aiDue!) return;
    _aiDue = null;
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  int? _plan() {
    final level = _s.aiLevel;
    if (_st.ready) {
      if (_st.kind != 0 || _st.left < 2 || _react.nextInt(100) >= _g.aiEarlyPct[level - 1]) return null;
      return _st.tick + 1 + _react.nextInt(_st.left - 1);
    }
    final base = (_st.kind == 0 ? _g.aiReactMs : _g.aiFindMs)[level - 1];
    final ms = base + _react.nextInt(2 * _g.aiJitterMs + 1) - _g.aiJitterMs;
    return _st.tick + math.max(1, ms * _g.tickHz ~/ 1000);
  }

  bool _canTouch(Seat phys) => playing && !isGuide(phys) && _rules.canTap(_st, rulesOf(phys));

  void _onTable(SeatPointer p, KdodrivField field) {
    if (p.phase != PointerPhase.down || !_canTouch(p.seat)) return;
    final pick = field.pickAt(p.seat, p.local, _st);
    if (pick != null) _apply(KdodrivAction.tap(rulesOf(p.seat), pick));
  }

  bool _canHint(Seat phys) => _canTouch(phys) && _st.go && _st.kind != 0 && (hints[phys] ?? 0) > 0;

  void _askHint(Seat phys) {
    if (!_canHint(phys)) return;
    hints[phys] = hints[phys]! - 1;
    final action = KdodrivAction.tap(rulesOf(phys), _st.answer);
    guideSpeak(hintKey(_rules.explain(_st, action)));
    setState(() => _hint[phys] = (round: _st.round, pick: action.pick));
    _hintTimer?.cancel();
    _hintTimer = Timer(Duration(milliseconds: _g.hintMs), () {
      if (mounted) setState(_hint.clear);
    });
  }

  KdodrivHalf _half(Seat p) {
    final h = _hint[p];
    return KdodrivHalf(phys: p, seat: rulesOf(p), hint: h != null && h.round == _st.round ? h.pick : null);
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
            apronMin: tableTuning.apronMinDp,
            square: false,
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final field = KdodrivField(layout.table.size, turnTop: _s.mode == SeatMode.naproti);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(
                size: field.size,
                painter: KdodrivPainter(
                  field: field,
                  state: _st,
                  halves: [_half(Seat.a), _half(Seat.b)],
                  figures: _figures,
                  timeS: clock.elapsedMilliseconds / 1000,
                  phaseS: (clock.elapsedMilliseconds - _phaseMs) / 1000,
                ),
              ),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing ? HalfTouch(field.halfOf) : const TurnTouch(null),
              onTable: (p) => _onTable(p, field),
            ),
          );
        },
      ),
    );
  }

  /// The apron line of [seat] (spec "Naproti": text only in the aprons).
  String? _notice(Seat seat) {
    if (phase != TablePhase.play) return null;
    final s = _st;
    if (s.done) {
      if (s.lastSeat == null) return tr(locale, MessageKey.kdodrivNobody);
      final mine = s.lastSeat == seat;
      return switch (s.outcome) {
        'win' => tr(locale, mine ? MessageKey.kdodrivPoint : MessageKey.kdodrivLost),
        'early' => mine ? tr(locale, MessageKey.kdodrivEarly) : tr(locale, MessageKey.kdodrivPoint),
        _ => mine ? tr(locale, MessageKey.kdodrivWrong) : tr(locale, MessageKey.kdodrivPoint),
      };
    }
    if (s.kind == 0) return tr(locale, MessageKey.kdodrivWake);
    if (s.ready) {
      return s.extra > 0
          ? tr(locale, MessageKey.kdodrivExtra)
          : tr(locale, MessageKey.kdodrivRound, {'n': s.round, 'm': s.config.rounds});
    }
    return tr(locale, s.kind == 1 ? MessageKey.kdodrivFind : MessageKey.kdodrivCount);
  }

  Widget _apron(Seat p) {
    final seat = rulesOf(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(seat)}',
        toMove: playing && _st.go,
        guide: isGuide(p),
        notice: _notice(seat),
        hintsLeft: hints[p],
        onHint: _canHint(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
