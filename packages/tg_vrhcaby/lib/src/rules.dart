import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'board.dart';

/// Vrhcáby (backgammon), specs/games/vrhcaby.md version 1. Pure Dart: no Flutter here (a test checks it).

class VrhcabyConfig {
  const VrhcabyConfig({
    this.junior = false,
    this.aiErrorPct = const [40, 20, 8, 0, 0],
    this.aiReplies = const [0, 0, 0, 2, 5],
    this.aiNodes = 20000,
    this.setup,
  });

  factory VrhcabyConfig.fromJson(Map<String, Object?> j) => VrhcabyConfig(
    junior: j['junior'] as bool? ?? false,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 20, 8, 0, 0],
    aiReplies: (j['aiReplies'] as List?)?.cast<int>() ?? const [0, 0, 0, 2, 5],
    aiNodes: j['aiNodes'] as int? ?? 20000,
    setup: (j['setup'] as Map?)?.cast<String, Object?>(),
  );

  final bool junior;
  final List<int> aiErrorPct, aiReplies;
  final int aiNodes;

  /// `{points, bar, off}` instead of the start position (vectors and tests).
  final Map<String, Object?>? setup;
}

class VrhcabyState {
  const VrhcabyState({
    required this.config,
    required this.pos,
    required this.dice,
    required this.rolled,
    required this.turn,
    required this.turns,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final VrhcabyConfig config;
  final Pos pos;

  /// Dice values still to use; empty = the seat to move has not rolled yet.
  final List<int> dice;

  /// The last roll `[d1, d2]`, kept after the turn passed; empty before the first roll.
  final List<int> rolled;
  final Seat turn;
  final int turns;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  VrhcabyState copyWith({Pos? pos, List<int>? dice, List<int>? rolled, Seat? turn, int? turns, int? rng}) =>
      VrhcabyState(
        config: config,
        pos: pos ?? this.pos,
        dice: dice ?? this.dice,
        rolled: rolled ?? this.rolled,
        turn: turn ?? this.turn,
        turns: turns ?? this.turns,
        over: over,
        winner: winner,
        rng: rng ?? this.rng,
      );
}

/// `{by, op: roll}`, `{by, op: move, from, to, die}` or `{by: timeout}`.
class VrhcabyAction {
  const VrhcabyAction.roll(Seat this.by) : roll = true, from = -1, to = -1, die = 0;
  const VrhcabyAction.move(Seat this.by, this.from, this.to, this.die) : roll = false;
  const VrhcabyAction.timeout() : by = null, roll = false, from = -1, to = -1, die = 0;

  final Seat? by;
  final bool roll;
  final int from, to, die;

  bool get isMove => by != null && !roll;
  Step get step => (from: from, to: to, die: die);

  Map<String, Object?> toJson() => by == null
      ? {'by': 'timeout'}
      : roll
      ? {'by': by!.id, 'op': 'roll'}
      : {'by': by!.id, 'op': 'move', 'from': from, 'to': to, 'die': die};

  @override
  bool operator ==(Object other) =>
      other is VrhcabyAction &&
      other.by == by &&
      other.roll == roll &&
      other.from == from &&
      other.to == to &&
      other.die == die;

  @override
  int get hashCode => Object.hash(by, roll, from, to, die);

  @override
  String toString() => toJson().toString();
}

class VrhcabyResult extends TableResult {
  VrhcabyResult(this.winner, this.offA, this.offB, this.turns, {this.gammon = false});

  @override
  final Seat? winner;
  final int offA, offB, turns;

  /// The winner bore off everything while the loser bore off nothing.
  final bool gammon;

  @override
  int get scoreA => offA;
  @override
  int get scoreB => offB;
  @override
  int get stars => switch (winner) {
    Seat.a => gammon ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'turns': turns};
}

class VrhcabyRules extends TableRules<VrhcabyState, VrhcabyAction, VrhcabyResult> {
  @override
  String get id => 'vrhcaby';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  VrhcabyState init(Map<String, Object?> config, int seed) {
    final cfg = VrhcabyConfig.fromJson(config);
    final setup = cfg.setup;
    final pos = setup == null
        ? Pos.start(junior: cfg.junior)
        : () {
            final bar = (setup['bar'] as List? ?? const [0, 0]).cast<int>();
            final off = (setup['off'] as List? ?? const [0, 0]).cast<int>();
            return Pos(List.of((setup['points'] as List).cast<int>()), bar[0], bar[1], off[0], off[1]);
          }();
    return VrhcabyState(
      config: cfg,
      pos: pos,
      dice: const [],
      rolled: const [],
      turn: Seat.a,
      turns: 0,
      over: false,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(VrhcabyState s) => s.over ? null : s.turn;

  /// Legal steps of the seat to move after its roll.
  List<Step> steps(VrhcabyState s) => MoveGen().legal(s.pos, s.turn, s.dice);

  @override
  List<VrhcabyAction> legalActions(VrhcabyState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    if (s.dice.isEmpty) return [VrhcabyAction.roll(seat)];
    return [for (final st in steps(s)) VrhcabyAction.move(seat, st.from, st.to, st.die)];
  }

  @override
  VrhcabyState apply(VrhcabyState s, VrhcabyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) {
      final pa = s.pos.pips(Seat.a), pb = s.pos.pips(Seat.b);
      return _end(s, pa == pb ? null : (pa < pb ? Seat.a : Seat.b));
    }
    if (a.by != s.turn) throw IllegalAction(id, a.toJson());
    if (a.roll) {
      if (s.dice.isNotEmpty) throw IllegalAction(id, a.toJson());
      final r = Prng(s.rng);
      final d1 = 1 + r.nextInt(6), d2 = 1 + r.nextInt(6);
      final rolled = s.copyWith(dice: d1 == d2 ? [d1, d1, d1, d1] : [d1, d2], rolled: [d1, d2], rng: r.state);
      return steps(rolled).isEmpty ? _pass(rolled) : rolled;
    }
    if (!steps(s).contains(a.step)) throw IllegalAction(id, a.toJson());
    final (pos, _) = s.pos.play(a.step, s.turn);
    final next = s.copyWith(pos: pos, dice: withoutDie(s.dice, a.die));
    if (pos.left(s.turn) == 0) return _end(next, s.turn);
    return steps(next).isEmpty ? _pass(next) : next;
  }

  VrhcabyState _pass(VrhcabyState s) => s.copyWith(dice: const [], turn: s.turn.other, turns: s.turns + 1);

  VrhcabyState _end(VrhcabyState s, Seat? winner) => VrhcabyState(
    config: s.config,
    pos: s.pos,
    dice: const [],
    rolled: s.rolled,
    turn: s.turn,
    turns: s.turns,
    over: true,
    winner: winner,
    rng: s.rng,
  );

  @override
  VrhcabyResult? result(VrhcabyState s) {
    if (!s.over) return null;
    final w = s.winner;
    final gammon = w != null && s.pos.left(w) == 0 && s.pos.off(w.other) == 0;
    return VrhcabyResult(w, s.pos.offA, s.pos.offB, s.turns, gammon: gammon);
  }

  @override
  VrhcabyAction aiAction(VrhcabyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (s.dice.isEmpty) return VrhcabyAction.roll(seat);
    final legal = steps(s);
    if (legal.length == 1) return VrhcabyAction.move(seat, legal[0].from, legal[0].to, legal[0].die);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) {
      final st = legal[ai.nextInt(legal.length)];
      return VrhcabyAction.move(seat, st.from, st.to, st.die);
    }
    final st = VrhcabyAi(MoveGen(), s.config.aiNodes).bestFirstStep(s.pos, seat, s.dice, s.config.aiReplies[level - 1]);
    return VrhcabyAction.move(seat, st.from, st.to, st.die);
  }

  @override
  List<GameEvent> events(VrhcabyState prev, VrhcabyAction a, VrhcabyState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    if (a.roll) {
      final d1 = next.rolled[0], d2 = next.rolled[1];
      final detail = d1 == d2 ? 'special' : (d1 + d2 >= 9 ? 'high' : (d1 + d2 <= 4 ? 'low' : ''));
      return [
        GameEvent(GameEventType.rolled, seat: seat, detail: detail),
        if (next.turn != seat) ...[
          GameEvent(GameEventType.blocked, seat: seat.other),
          GameEvent(GameEventType.turnPassed, seat: next.turn),
        ],
      ];
    }
    final hit = prev.pos.play(a.step, seat).$2;
    final onBoard = next.pos.left(seat);
    return [
      GameEvent(GameEventType.moved, seat: seat, pieces: [a.from], cells: [a.from, a.to]),
      if (hit) GameEvent(GameEventType.captured, seat: seat, cells: [a.to]),
      if (a.to == vrhcabyOff) GameEvent(GameEventType.scored, seat: seat, cells: [a.from]),
      if (a.to == vrhcabyOff && onBoard >= 1 && onBoard <= 2) GameEvent(GameEventType.nearWin, seat: seat),
      if (next.over) _endEvent(next) else if (next.turn != seat) GameEvent(GameEventType.turnPassed, seat: next.turn),
    ];
  }

  GameEvent _endEvent(VrhcabyState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(VrhcabyState s, VrhcabyAction action) {
    if (!action.isMove) return HintReason.generic;
    final seat = action.by!;
    final (after, hit) = s.pos.play(action.step, seat);
    if (hit) return HintReason.capture;
    if (action.to == vrhcabyOff) return HintReason.score;
    if (s.pos.at(action.to, seat) == 1) return HintReason.block;
    final before = exposedBlots(s.pos, seat), now = exposedBlots(after, seat);
    if (now.all < before.all) return HintReason.safe;
    if (now.near > before.near) return HintReason.risk;
    if (action.from == vrhcabyBar) return HintReason.develop;
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(VrhcabyState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  VrhcabyAction actionFromJson(Map<String, Object?> json) {
    final by = json['by'] as String;
    if (by == 'timeout') return const VrhcabyAction.timeout();
    if (json['op'] == 'roll') return VrhcabyAction.roll(Seat.fromId(by));
    return VrhcabyAction.move(Seat.fromId(by), json['from'] as int, json['to'] as int, json['die'] as int);
  }

  @override
  Map<String, Object?> actionToJson(VrhcabyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(VrhcabyState s) => {
    'points': s.pos.points,
    'bar': [s.pos.barA, s.pos.barB],
    'off': [s.pos.offA, s.pos.offB],
    'dice': s.dice,
    'rolled': s.rolled,
    'turn': s.turn.id,
    'turns': s.turns,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
