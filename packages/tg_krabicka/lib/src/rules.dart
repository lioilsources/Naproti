import 'package:table_api/table_api.dart';

import 'ai.dart';

/// Zavři krabičku, specs/games/krabicka.md version 2. Pure Dart: no Flutter here (a test checks it).

class KrabickaConfig {
  KrabickaConfig({
    this.tiles = 9,
    this.dice = const [6, 6],
    this.oneDie = true,
    this.rounds = 3,
    this.aiErrorPct = const [100, 20, 10, 4, 0],
    this.extraRolls = const [0, 0],
  }) {
    if (extraRolls.length != 2 || extraRolls.any((n) => n < 0)) {
      throw ArgumentError.value(extraRolls, 'extraRolls', 'two counts ≥ 0');
    }
    if (tiles < 6 || tiles > 12) throw ArgumentError.value(tiles, 'tiles', '6..12');
    if (dice.isEmpty || dice.length > 2 || dice.any((f) => f < 4 || f > 12)) {
      throw ArgumentError.value(dice, 'dice', 'one or two dice d4..d12');
    }
    if (dice.fold(0, (a, b) => a + b) > 12) throw ArgumentError.value(dice, 'dice', 'sum at most 12');
    if (rounds < 1) throw ArgumentError.value(rounds, 'rounds', 'at least 1');
    if (aiErrorPct.length != 5) throw ArgumentError.value(aiErrorPct, 'aiErrorPct', 'five levels');
  }

  factory KrabickaConfig.fromJson(Map<String, Object?> j) => KrabickaConfig(
    tiles: j['tiles'] as int? ?? 9,
    dice: (j['dice'] as List?)?.cast<int>() ?? const [6, 6],
    oneDie: j['oneDie'] as bool? ?? true,
    rounds: j['rounds'] as int? ?? 3,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [100, 20, 10, 4, 0],
    extraRolls: (j['extraRolls'] as List?)?.cast<int>() ?? const [0, 0],
  );

  final int tiles;
  final List<int> dice;
  final bool oneDie;
  final int rounds;
  final List<int> aiErrorPct;

  /// Fair play (8.4, version 2): rolls of seat A and B per turn that may be thrown again when nothing can be shut.
  final List<int> extraRolls;

  List<int> get full => [for (var t = 1; t <= tiles; t++) t];

  Map<String, Object?> toJson() => {
    'tiles': tiles,
    'dice': dice,
    'oneDie': oneDie,
    'rounds': rounds,
    'aiErrorPct': aiErrorPct,
    'extraRolls': extraRolls,
  };
}

class KrabickaState {
  const KrabickaState({
    required this.config,
    required this.open,
    required this.score,
    required this.banked,
    required this.shut,
    required this.turn,
    required this.round,
    required this.need,
    required this.dice,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
    this.spare = const [0, 0],
  });

  final KrabickaConfig config;

  /// Fair play: rolls seat A and B may still throw again in their current turn (config `extraRolls`).
  final List<int> spare;

  /// Standing tiles of seat A's and seat B's box, ascending.
  final List<List<int>> open;
  final List<int> score, banked, shut;
  final Seat turn;
  final int round;

  /// 0 = the seat to move rolls; else the sum it has to shut.
  final int need;

  /// Faces of the last roll.
  final List<int> dice;
  final int plies;
  final bool over;
  final Seat? winner;
  final int rng;

  List<int> openOf(Seat s) => open[s.index];

  KrabickaState copyWith({
    List<List<int>>? open,
    List<int>? score,
    List<int>? banked,
    List<int>? shut,
    Seat? turn,
    int? round,
    int? need,
    List<int>? dice,
    int? plies,
    bool? over,
    Seat? winner,
    int? rng,
    List<int>? spare,
  }) => KrabickaState(
    spare: spare ?? this.spare,
    config: config,
    open: open ?? this.open,
    score: score ?? this.score,
    banked: banked ?? this.banked,
    shut: shut ?? this.shut,
    turn: turn ?? this.turn,
    round: round ?? this.round,
    need: need ?? this.need,
    dice: dice ?? this.dice,
    plies: plies ?? this.plies,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

enum KrabickaOp { roll, shut, timeout }

/// `{by, op: roll, n}`, `{by, op: shut, tiles}` or `{by: timeout}`.
class KrabickaAction {
  const KrabickaAction.roll(Seat this.by, this.n) : op = KrabickaOp.roll, tiles = const [];
  const KrabickaAction.shut(Seat this.by, this.tiles) : op = KrabickaOp.shut, n = 0;
  const KrabickaAction.timeout() : by = null, op = KrabickaOp.timeout, n = 0, tiles = const [];

  final Seat? by;
  final KrabickaOp op;

  /// Dice thrown (roll).
  final int n;

  /// Tiles shut, ascending (shut).
  final List<int> tiles;

  Map<String, Object?> toJson() => switch (op) {
    KrabickaOp.timeout => {'by': 'timeout'},
    KrabickaOp.roll => {'by': by!.id, 'op': 'roll', 'n': n},
    KrabickaOp.shut => {'by': by!.id, 'op': 'shut', 'tiles': tiles},
  };

  @override
  bool operator ==(Object other) =>
      other is KrabickaAction &&
      other.by == by &&
      other.op == op &&
      other.n == n &&
      other.tiles.length == tiles.length &&
      Iterable.generate(tiles.length).every((i) => other.tiles[i] == tiles[i]);

  @override
  int get hashCode => Object.hash(by, op, n, Object.hashAll(tiles));

  @override
  String toString() => toJson().toString();
}

class KrabickaResult extends TableResult {
  KrabickaResult(this.winner, this.banked, this.rounds, this.shut);

  @override
  final Seat? winner;
  final List<int> banked;
  final int rounds;
  final List<int> shut;

  @override
  int get scoreA => banked[0];
  @override
  int get scoreB => banked[1];
  @override
  int get stars => switch (winner) {
    Seat.a => 3,
    null => 2,
    Seat.b => shut[0] > 0 ? 2 : 1,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rounds': rounds, 'shut': shut};
}

/// Bit mask of tiles (bit t−1 for tile t).
int maskOf(Iterable<int> tiles) => tiles.fold(0, (m, t) => m | (1 << (t - 1)));
List<int> tilesOf(int mask) => [
  for (var t = 1; mask >> (t - 1) != 0; t++)
    if (mask & (1 << (t - 1)) != 0) t,
];
int popCount(int m) {
  var c = 0;
  for (var x = m; x != 0; x &= x - 1) {
    c++;
  }
  return c;
}

int _sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);

class KrabickaRules extends TableRules<KrabickaState, KrabickaAction, KrabickaResult> {
  @override
  String get id => 'krabicka';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  KrabickaState init(Map<String, Object?> config, int seed) {
    final c = KrabickaConfig.fromJson(config);
    return KrabickaState(
      config: c,
      open: [c.full, c.full],
      score: const [0, 0],
      banked: const [0, 0],
      shut: const [0, 0],
      turn: Seat.a,
      round: 1,
      need: 0,
      dice: const [],
      plies: 0,
      over: false,
      winner: null,
      rng: Prng(seed).state,
      spare: c.extraRolls,
    );
  }

  @override
  Seat? toMove(KrabickaState s) => s.over ? null : s.turn;

  /// True when the seat to move may roll the first die alone (spec "Config" `oneDie`).
  static bool oneDieAllowed(KrabickaState s) =>
      s.need == 0 &&
      s.config.oneDie &&
      s.config.dice.length == 2 &&
      s.openOf(s.turn).every((t) => t <= s.config.dice[0]);

  /// Masks of [open] tiles summing to [need], in legalActions order (spec "Akce").
  static List<int> combos(List<int> open, int need) {
    final m = maskOf(open);
    final out = <int>[];
    for (var sub = m; sub > 0; sub = (sub - 1) & m) {
      if (_sum(tilesOf(sub)) == need) out.add(sub);
    }
    out.sort((x, y) {
      final c = popCount(x).compareTo(popCount(y));
      return c != 0 ? c : y.compareTo(x);
    });
    return out;
  }

  @override
  List<KrabickaAction> legalActions(KrabickaState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    if (s.need == 0) {
      return [KrabickaAction.roll(seat, s.config.dice.length), if (oneDieAllowed(s)) KrabickaAction.roll(seat, 1)];
    }
    return [for (final m in combos(s.openOf(seat), s.need)) KrabickaAction.shut(seat, tilesOf(m))];
  }

  @override
  KrabickaState apply(KrabickaState s, KrabickaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.op == KrabickaOp.timeout) {
      final (x, y) = (s.banked[0], s.banked[1]);
      return s.copyWith(over: true, winner: x == y ? null : (x < y ? Seat.a : Seat.b));
    }
    if (a.by != s.turn || !legalActions(s, s.turn).contains(a)) throw IllegalAction(id, a.toJson());
    final seat = s.turn;
    if (a.op == KrabickaOp.roll) {
      final r = Prng(s.rng);
      final faces = [for (var i = 0; i < a.n; i++) 1 + r.nextInt(s.config.dice[i])];
      final total = _sum(faces);
      final rolled = s.copyWith(dice: faces, rng: r.state, plies: s.plies + 1);
      if (combos(s.openOf(seat), total).isNotEmpty) return rolled.copyWith(need: total);
      // Fair play (spec "Průvodce"): with a spare roll left the turn goes on and the seat rolls again.
      if (s.spare[seat.index] > 0) return rolled.copyWith(spare: [...s.spare]..[seat.index] -= 1);
      return _endTurn(rolled);
    }
    final left = [
      for (final t in s.openOf(seat))
        if (!a.tiles.contains(t)) t,
    ];
    final open = [...s.open]..[seat.index] = left;
    final next = s.copyWith(open: open, need: 0, plies: s.plies + 1);
    if (left.isNotEmpty) return next;
    return _endTurn(next.copyWith(shut: [...s.shut]..[seat.index] += 1));
  }

  /// The seat to move scores its standing tiles; the turn, the round or the game moves on (spec "Průběh").
  KrabickaState _endTurn(KrabickaState s) {
    final seat = s.turn;
    final score = [...s.score]..[seat.index] += _sum(s.openOf(seat));
    if (seat == Seat.b && s.round >= s.config.rounds) {
      final (x, y) = (score[0], score[1]);
      return s.copyWith(
        score: score,
        banked: score,
        need: 0,
        over: true,
        winner: x == y ? null : (x < y ? Seat.a : Seat.b),
      );
    }
    final open = [...s.open]..[seat.other.index] = s.config.full;
    final spare = [...s.spare]..[seat.other.index] = s.config.extraRolls[seat.other.index];
    final next = s.copyWith(score: score, open: open, turn: seat.other, need: 0, spare: spare);
    return seat == Seat.b ? next.copyWith(banked: score, round: s.round + 1) : next;
  }

  @override
  KrabickaResult? result(KrabickaState s) => s.over ? KrabickaResult(s.winner, s.banked, s.round, s.shut) : null;

  @override
  KrabickaAction aiAction(KrabickaState s, Seat seat, int level, Prng ai) {
    final legal = legalActions(s, seat);
    if (legal.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (legal.length == 1) return legal.first;
    if (ai.nextInt(100) < s.config.aiErrorPct[(level - 1).clamp(0, 4)]) return legal[ai.nextInt(legal.length)];
    if (level <= 2) return legal.first;
    final dp = KrabickaDp.of(s.config.tiles, s.config.dice, s.config.oneDie);
    final mask = maskOf(s.openOf(seat));
    var best = legal.first;
    var bestV = 1 << 40;
    for (final a in legal) {
      final v = a.op == KrabickaOp.roll ? dp.rollValue(mask, a.n) : dp.value(mask & ~maskOf(a.tiles));
      if (v < bestV) (best, bestV) = (a, v);
    }
    return best;
  }

  @override
  HintReason explain(KrabickaState s, KrabickaAction action) =>
      action.op == KrabickaOp.shut && action.tiles.length == s.openOf(s.turn).length
      ? HintReason.score
      : HintReason.generic;

  @override
  List<GameEvent> events(KrabickaState prev, KrabickaAction a, KrabickaState next) {
    if (a.op == KrabickaOp.timeout) return [_endEvent(next)];
    final seat = a.by!;
    final out = <GameEvent>[];
    var ended = next.turn != prev.turn || next.over;
    if (a.op == KrabickaOp.roll) {
      final f = next.dice;
      final high = _sum(f) == _sum(prev.config.dice.take(f.length));
      out.add(
        GameEvent(GameEventType.rolled, seat: seat, detail: high ? 'high' : (f.every((x) => x == 1) ? 'low' : '')),
      );
      if (ended) {
        out.add(GameEvent(GameEventType.blocked, seat: seat, pieces: prev.openOf(seat)));
      } else if (next.need == 0) {
        // A spare roll (fair play): nothing fits, but the same seat rolls again.
        out.add(GameEvent(GameEventType.blocked, seat: seat, pieces: prev.openOf(seat), detail: 'again'));
      }
    } else {
      out.add(GameEvent(GameEventType.moved, seat: seat, pieces: a.tiles));
      final left = prev.openOf(seat).length - a.tiles.length;
      if (left == 0) {
        out.add(GameEvent(GameEventType.scored, seat: seat, detail: 'shut'));
      } else if (left == 1 && prev.openOf(seat).length > 1) {
        out.add(GameEvent(GameEventType.nearWin, seat: seat, pieces: next.openOf(seat)));
      }
    }
    if (ended) out.add(next.over ? _endEvent(next) : GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(KrabickaState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  Map<String, Object?> view(KrabickaState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..['tiles'] = s.config.tiles
    ..['oneDie'] = oneDieAllowed(s);

  @override
  KrabickaAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KrabickaAction.timeout();
    final by = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'roll' => KrabickaAction.roll(by, json['n'] as int),
      'shut' => KrabickaAction.shut(by, (json['tiles'] as List).cast<int>()),
      _ => throw IllegalAction(id, json),
    };
  }

  @override
  Map<String, Object?> actionToJson(KrabickaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KrabickaState s) => {
    'open': s.open,
    'score': s.score,
    'banked': s.banked,
    'shut': s.shut,
    'turn': s.turn.id,
    'round': s.round,
    'need': s.need,
    'dice': s.dice,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
    'spare': s.spare,
  };
}
