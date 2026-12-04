import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

part 'board.dart';

/// One stone group in flight: [count] stones from [from] to [to] (on top of [toBase] already there).
/// [hand]: the stones come from the sower's hand, so [from] does not lose them.
typedef _Step = ({int from, int to, int count, bool hand, int ms});

/// Mankala at the table (specs/games/mankala.md): pits along each player's edge, stores at the ends,
/// stones sown one by one.
class MankalaGame extends StatefulWidget {
  const MankalaGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.skin,
    this.junior = false,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(MankalaState state)? onState;

  /// The world's art: `props.stone` or `props.marble`; without it the stones are L0.
  final Skin? skin;

  /// Junior variant: `stones_junior` per pit.
  final bool junior;

  @override
  State<MankalaGame> createState() => _MankalaGameState();
}

class _MankalaGameState extends State<MankalaGame> with TickerProviderStateMixin, TableShell<MankalaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesMankala get _g => _s.tuning.games.mankala;

  final _rules = MankalaRules();
  late MankalaState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  ui.Image? _stoneImage;
  int _last = -1;
  bool _extra = false;
  ({List<int> base, List<_Step> steps, double t0})? _anim;
  ({int pit, String text, Seat seat})? _hint;
  Timer? _hintTimer, _moveTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      _sounds();
    })..start();
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    final img = await skin.image('props.stone') ?? await skin.image('props.marble');
    if (mounted && img != null) setState(() => _stoneImage = img);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'stones': widget.junior ? _g.stonesJunior : _g.stones,
      'aiDepth': _g.aiDepth,
      'aiErrorPct': _g.aiErrorPct,
      'aiNodes': _g.aiNodes,
      'starMargin': _g.starMargin,
    }, roundSeed);
    resetShell(first: first);
    _moveTimer?.cancel();
    _last = -1;
    _extra = false;
    _anim = null;
    _hint = null;
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _moveTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const MankalaAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  /// The flights of one move: sowing stone by stone, the capture, the end sweep (spec "Naproti").
  List<_Step> _steps(MankalaState prev, MankalaAction a) {
    if (a.by == null) {
      return [
        for (final (p, c) in sweepAll(List<int>.of(prev.pits)))
          (from: p, to: storeOf(ownerOf(p)!), count: c, hand: false, ms: _g.takeMs),
      ];
    }
    final seat = a.by!;
    final w = sow(prev.pits, seat, a.pit);
    final out = <_Step>[
      for (var k = 0; k < w.path.length; k++)
        (from: k == 0 ? a.pit : w.path[k - 1], to: w.path[k], count: 1, hand: true, ms: _g.sowMs),
    ];
    if (w.captured >= 0) {
      final store = storeOf(seat);
      out.add((from: w.path.last, to: store, count: 1, hand: false, ms: _g.takeMs));
      out.add((from: w.captured, to: store, count: prev.pits[w.captured], hand: false, ms: _g.takeMs));
    }
    for (final (p, c) in w.sweep) {
      out.add((from: p, to: storeOf(ownerOf(p)!), count: c, hand: false, ms: _g.takeMs));
    }
    return out;
  }

  void _apply(MankalaAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    widget.onState?.call(_st);
    _hintTimer?.cancel();
    final steps = _steps(prev, a);
    final base = List<int>.of(prev.pits);
    if (a.by != null) base[a.pit] = 0;
    final w = a.by == null ? null : sow(prev.pits, a.by!, a.pit);
    setState(() {
      _hint = null;
      _last = a.pit;
      _extra = w?.extra ?? false;
      _anim = steps.isEmpty ? null : (base: base, steps: steps, t0: _frame.value);
    });
    _landed = 0;
    final at = steps.fold(0, (a, st) => a + st.ms);
    _moveTimer?.cancel();
    _moveTimer = Timer(Duration(milliseconds: at + 60), () {
      if (!mounted) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  /// Steps of the current animation that already landed (each lands with a sound).
  int _landed = 0;

  void _sounds() {
    final anim = _anim;
    if (anim == null) return;
    var ms = (_frame.value - anim.t0) * 1000;
    var k = 0;
    while (k < anim.steps.length && ms >= anim.steps[k].ms) {
      ms -= anim.steps[k].ms;
      k++;
    }
    for (; _landed < k; _landed++) {
      _s.sound.play(anim.steps[_landed].hand ? 'place' : 'capture');
    }
  }

  /// Counts and flying stones to draw now.
  ({List<int> counts, List<({int from, int to, int toBase, int count, double t})> flying}) _frameView() {
    final anim = _anim;
    if (anim == null) return (counts: _st.pits, flying: const []);
    final counts = List<int>.of(anim.base);
    var ms = (_frame.value - anim.t0) * 1000;
    for (final st in anim.steps) {
      if (!st.hand) counts[st.from] -= st.count;
      if (ms < st.ms) {
        final t = (ms / st.ms).clamp(0.0, 1.0);
        return (counts: counts, flying: [(from: st.from, to: st.to, toBase: counts[st.to], count: st.count, t: t)]);
      }
      counts[st.to] += st.count;
      ms -= st.ms;
    }
    return (counts: counts, flying: const []);
  }

  /// The highlight colour of [cell], or null.
  int? _glow(int cell) {
    if (_hint?.pit == cell) return Tokens.colorBoardSelected;
    final mover = _physToMove;
    if (playing && _anim == null && mover != null && !isGuide(mover) && _st.turn == ownerOf(cell)) {
      if (_st.pits[cell] > 0) return Tokens.colorBoardHighlight;
    }
    if (cell == _last && _anim == null) return Tokens.colorBoardLastMove;
    return null;
  }

  void _onTable(SeatPointer p, _Board board) {
    if (p.phase != PointerPhase.down) return;
    final pit = board.hit(p.local, MankalaRules.moves(_st.pits, _st.turn));
    if (pit >= 0) _apply(MankalaAction(_st.turn, pit));
  }

  void _askHint(Seat p) {
    if (_anim != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.plies, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (pit: a.pit, text: tr(locale, key), seat: p));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  _Board _board(Size size, double deg) => _Board(
    size,
    flip: flip,
    projection: TableProjection(size, deg: deg, camera: _t.tilt.camera),
  );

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
            apronMin: _t.apronMinDp,
            square: false,
            aspect: _g.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  _board(size, 0).pitR * 2,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _BoardPainter(this, _board(size, seesaw.deg))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _anim != null || seesaw.swinging),
              onTable: (p) => _onTable(p, _board(size, seesaw.deg)),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (toMove) {
      notice = tr(
        locale,
        _extra ? MessageKey.mankalaExtra : (_st.plies == 0 ? MessageKey.mankalaPick : MessageKey.yourTurn),
      );
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.store(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
