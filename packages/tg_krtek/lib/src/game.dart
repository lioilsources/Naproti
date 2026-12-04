import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'field.dart';
import 'table_rules.dart';

/// Krtek at the table (specs/games/krtek.md v2): each seat whacks the moles in its own half, both at once; the
/// moles pop up in the same holes at the same time for both. In solo the guide whacks after its reaction time.
class KrtekGame extends StatefulWidget {
  const KrtekGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KrtekV2State state)? onState;
  final Skin? skin;

  @override
  State<KrtekGame> createState() => _KrtekGameState();
}

class _KrtekGameState extends State<KrtekGame> with TickerProviderStateMixin, TableShell<KrtekGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKrtek get _g => _s.tuning.games.krtek;

  final _rules = KrtekTable();
  late KrtekV2State _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  final _sprites = FigureSprites.l0();
  late final _figures = FigurePainter(_sprites);
  late Map<Seat, Prng> _ai;
  late Prng _react;
  int? _aiDue;
  int _secondsShown = -1;

  /// Recent whacks per physical seat: hole → clock ms of the whack.
  final Map<Seat, Map<int, int>> _hits = {Seat.a: {}, Seat.b: {}};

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

  /// The world's critter (9.2 "vylézá v Krtkovi") for both halves; L0 code drawing otherwise.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final sheet = await skin.figure(null, Role.critter);
    if (sheet == null || !mounted) return;
    setState(() {
      _figures.sheets[(0, Role.critter)] = sheet;
      _figures.sheets[(1, Role.critter)] = sheet;
    });
  }

  @override
  void newGame() => _start(first: false);

  /// Pace 1–5: the guide's level in solo, the tuning's `level` at the table.
  int get _pace => _s.mode == SeatMode.solo ? _s.aiLevel : _g.level;

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init(krtekConfig(_g, _pace), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _react = Prng(roundSeed ^ 0x4B27);
    _aiDue = null;
    _secondsShown = -1;
    for (final m in _hits.values) {
      m.clear();
    }
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    _sprites.dispose();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(KrtekV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    var changed = false;
    for (final e in _rules.events(prev, a, _st)) {
      switch (e.type) {
        case GameEventType.scored:
          _s.sound.play('capture');
          changed = true;
        case GameEventType.mismatched:
          _s.sound.play('flip');
          changed = true;
        default:
      }
    }
    if (a.op == KrtekOp.hit) _hits[phys(a.by!)]![a.hole] = clock.elapsedMilliseconds;
    final secs = (_st.ticksLeft + _g.tickHz - 1) ~/ _g.tickHz;
    if (changed || secs != _secondsShown || _st.over) {
      _secondsShown = secs;
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const KrtekV2Action.timeout());
        break;
      }
      _apply(const KrtekV2Action.tick(1));
      _guide();
    }
  }

  /// Solo: once a mole shows in the guide's half, it whacks after its reaction time (spec "AI").
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    if (_st.targets(seat).isEmpty) {
      _aiDue = null;
      return;
    }
    _aiDue ??= _st.tick + _reactTicks();
    if (_st.tick < _aiDue!) return;
    _aiDue = null;
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  int _reactTicks() {
    final ms = _g.aiReactMs[_s.aiLevel - 1] + _react.nextInt(2 * _g.aiJitterMs + 1) - _g.aiJitterMs;
    return math.max(1, ms * _g.tickHz ~/ 1000);
  }

  void _onTable(SeatPointer p, KrtekField field) {
    if (p.phase != PointerPhase.down || !playing || _st.over || isGuide(p.seat)) return;
    final hole = field.holeAt(p.seat, p.local);
    if (hole != null) _apply(KrtekV2Action.hit(rulesOf(p.seat), hole));
  }

  KrtekHalf _half(Seat p) {
    final now = clock.elapsedMilliseconds;
    final hits = _hits[p]!..removeWhere((_, t) => now - t > _g.hitMs);
    return KrtekHalf(
      phys: p,
      team: rulesOf(p) == Seat.a ? 0 : 1,
      holes: _st.holesOf(rulesOf(p)),
      hits: {for (final e in hits.entries) e.key: (now - e.value) / _g.hitMs},
    );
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
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final field = KrtekField(layout.table.size, holes: _g.holes, turnTop: _s.mode == SeatMode.naproti);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(
                size: field.size,
                painter: KrtekPainter(
                  field: field,
                  halves: [_half(Seat.a), _half(Seat.b)],
                  figures: _figures,
                  upTicks: _g.upTicks[_pace - 1],
                  riseTicks: _g.riseTicks,
                  timeS: clock.elapsedMilliseconds / 1000,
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

  Widget _apron(Seat p) {
    final seat = rulesOf(p);
    final fresh = _st.scoreA + _st.scoreB + _st.hitsA + _st.hitsB == 0 && !isGuide(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(seat)}',
        toMove: playing,
        guide: isGuide(p),
        notice: phase != TablePhase.play
            ? null
            : fresh
            ? tr(locale, MessageKey.krtekWhack)
            : tr(locale, MessageKey.krtekTime, {'s': math.max(0, _secondsShown)}),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
