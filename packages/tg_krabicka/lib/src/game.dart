import 'dart:async';
import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart' show SpriteSheet;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board.dart';
import 'painter.dart';
import 'rules.dart';

part 'stage.dart';

/// Zavři krabičku at the table (specs/games/krabicka.md): a box at each edge, dice in the middle tray.
/// Tap the dice to roll, then tap tiles of your box until they make the roll.
class KrabickaGame extends StatefulWidget {
  const KrabickaGame({super.key, required this.setup, required this.onExit, this.onState, this.skin, this.variant});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KrabickaState state)? onState;
  final Skin? skin;

  /// 0 classic (1–9, 2×d6), 1 d12 (1–12, d12), 2 junior (1–6, d6); null = classic.
  final int? variant;

  @override
  State<KrabickaGame> createState() => _KrabickaGameState();
}

class _KrabickaGameState extends State<KrabickaGame> with TickerProviderStateMixin, TableShell<KrabickaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesKrabicka get _g => _s.tuning.games.krabicka;

  final _rules = KrabickaRules();
  late KrabickaState _st;
  late int _variant = widget.variant ?? 0;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  SpriteSheet? _dieSheet;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  KrabickaBoard? _board;
  final List<Timer> _timers = [];

  /// Tiles the mover has tapped so far (UI only; the action carries the whole set).
  final Set<int> _picked = {};
  bool _oneDie = false;
  ({Seat seat, List<int> faces, double t0})? _roll;

  /// Flip start per (rules seat, tile) for the flip animation.
  final Map<(int, int), double> _flips = {};

  /// A notice that holds the turn: nothing to shut, or the box shut.
  ({Seat seat, String text})? _flash;
  ({Seat seat, String text, List<int> tiles})? _hint;
  Timer? _hintTimer;
  Seat? _swungTo;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadDie();
  }

  Future<void> _loadDie() async {
    final sheet = await widget.skin?.die(_dieType.name);
    if (mounted) setState(() => _dieSheet = sheet);
  }

  DieType get _dieType => switch (_st.config.dice.first) {
    4 => DieType.d4,
    8 => DieType.d8,
    10 => DieType.d10,
    12 => DieType.d12,
    _ => DieType.d6,
  };

  Map<String, Object?> get _config => {
    'tiles': switch (_variant) {
      1 => _g.d12Tiles,
      2 => _g.juniorTiles,
      _ => _g.tiles,
    },
    'dice': switch (_variant) {
      1 => _g.d12Dice,
      2 => _g.juniorDice,
      _ => _g.dice,
    },
    'oneDie': _g.oneDie,
    'rounds': _g.rounds,
    'aiErrorPct': _g.aiErrorPct,
  };

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _cancelTimers();
    _st = _rules.init(_config, roundSeed);
    resetShell(first: first);
    _swungTo = null;
    _clearTurn();
    _flips.clear();
    _flash = null;
    widget.onState?.call(_st);
  }

  void _clearTurn() {
    _picked.clear();
    _oneDie = false;
    _roll = null;
    _hint = null;
  }

  /// Before the first roll the box can change: classic → d12 → junior (spec "Config").
  void _chooseVariant() {
    if (_st.plies != 0 || _busy) return;
    setState(() {
      _variant = (_variant + 1) % 3;
      _st = _rules.init(_config, roundSeed);
      _board = null;
    });
    widget.onState?.call(_st);
    _loadDie();
  }

  void _toggleDie() => setState(() => _oneDie = !_oneDie);

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void setPaused(bool p) {
    if (p) _swungTo = null;
    super.setPaused(p);
  }

  @override
  void dispose() {
    disposeShell();
    _cancelTimers();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _roll != null || _flash != null || _flipping;
  bool get _flipping => _flips.values.any((t0) => _frame.value - t0 < _g.flipMs / 1000);
  bool get _human => playing && !_busy && _physToMove != null && !isGuide(_physToMove!);

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const KrabickaAction.timeout());
      return;
    }
    final mover = _physToMove!;
    void guide() {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    }

    // Mid-turn the table already leans to the mover: no new swing, only the guide's think time.
    if (_swungTo == mover) {
      if (!isGuide(mover)) return;
      guideTimer?.cancel();
      guideTimer = Timer(Duration(milliseconds: _s.tuning.ai.thinkMs), () {
        if (mounted && playing && !_busy && _physToMove == mover) guide();
      });
      return;
    }
    _swungTo = mover;
    swingAndGuide(mover, () => _busy ? null : _physToMove, guide);
  }

  void _later(int ms, VoidCallback f) => _timers.add(Timer(Duration(milliseconds: ms), () => mounted ? f() : null));

  void _apply(KrabickaAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    widget.onState?.call(_st);
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    setState(_clearTurn);
    if (a.op == KrabickaOp.timeout) {
      afterMove();
      return;
    }
    final owner = phys(a.by!);
    final ended = _st.turn != prev.turn || _st.over;
    if (ended && !_st.over) {
      // The next seat opens its full box: its old flips are gone.
      _flips.removeWhere((k, _) => k.$1 == _st.turn.index);
    }
    void pass(MessageKey key) {
      setState(() => _flash = (seat: owner, text: tr(locale, key)));
      _later(_g.passMs, () {
        setState(() => _flash = null);
        afterMove();
      });
    }

    if (a.op == KrabickaOp.roll) {
      _s.sound.play('roll');
      setState(() => _roll = (seat: owner, faces: _st.dice, t0: _frame.value));
      _later(_s.tuning.dice.rollMs, () {
        setState(() => _roll = null);
        ended ? pass(MessageKey.krabickaNoMove) : afterMove();
      });
      return;
    }
    _s.sound.play('place');
    final now = _frame.value;
    setState(() {
      for (final t in a.tiles) {
        _flips[(a.by!.index, t)] = now;
      }
    });
    final shut = events.any((e) => e.type == GameEventType.scored);
    _later(_g.flipMs + 40, () {
      if (shut) {
        _s.sound.play('win');
        pass(MessageKey.krabickaShut);
      } else {
        setState(() {});
        afterMove();
      }
    });
  }

  void _onTable(SeatPointer p, KrabickaBoard board, TableProjection pr) {
    if (p.phase != PointerPhase.down || !_human || p.seat != _physToMove) return;
    final seat = _st.turn;
    if (_st.need == 0) {
      final one = _oneDie && KrabickaRules.oneDieAllowed(_st);
      _apply(KrabickaAction.roll(seat, one ? 1 : _st.config.dice.length));
      return;
    }
    final t = board.tileAt(pr.toBoard(p.local), p.seat);
    if (t == 0 || !_st.openOf(seat).contains(t)) return;
    if (_picked.contains(t)) {
      setState(() => _picked.remove(t));
      return;
    }
    final want = maskOf({..._picked, t});
    final combos = KrabickaRules.combos(_st.openOf(seat), _st.need).where((m) => m & want == want).toList();
    if (combos.isEmpty) return;
    if (combos.contains(want)) {
      _apply(KrabickaAction.shut(seat, tilesOf(want)));
      return;
    }
    setState(() => _picked.add(t));
  }

  void _askHint(Seat p) {
    if (_busy || _st.need == 0 || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.plies, seat));
    final reason = _rules.explain(_st, a);
    final key = reason == HintReason.generic ? MessageKey.krabickaHint : hintKey(reason);
    _hintTimer?.cancel();
    setState(() => _hint = (seat: p, text: tr(locale, key), tiles: a.tiles));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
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
            apronMin: _t.apronMinDp,
            puppets: _s.mode == SeatMode.loutky,
          );
          final side = layout.table.width;
          final b = _board;
          final board = b != null && b.side == side && b.tiles == _st.config.tiles
              ? b
              : (_board = KrabickaBoard(side, _st.config.tiles));
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  Size.square(side),
                  board.cellW,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.75,
                );
          return shellStack(
            layout: layout,
            table: _table(board),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, board, _projection(side)),
            ),
          );
        },
      ),
    );
  }

  TableProjection _projection(double side) =>
      TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera);
}
