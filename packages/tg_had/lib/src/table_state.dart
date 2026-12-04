import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/had.md, version 3: config, state, actions and result of the two-snake rules. Pure Dart.

class HadV2Config {
  const HadV2Config(
    this.base, {
    this.seats = 2,
    this.goal = 0,
    this.starEaten = const [],
    this.aiFill = const [],
    this.aiMiss = const [],
    this.speedPct = const [100, 100],
  });

  factory HadV2Config.fromJson(Map<String, Object?> j) {
    List<int> l(String k) => List.unmodifiable(((j[k] as List?) ?? const []).cast<int>());
    return HadV2Config(
      HadConfig.fromJson(j),
      seats: (j['seats'] as int?) ?? 2,
      goal: (j['goal'] as int?) ?? 0,
      starEaten: l('starEaten'),
      aiFill: l('aiFill'),
      aiMiss: l('aiMiss'),
      speedPct: List.unmodifiable(((j['speedPct'] as List?) ?? const [100, 100]).cast<int>()),
    );
  }

  /// [speedPct] of seats A and B (fair play, spec v3).
  factory HadV2Config.fromTuning(TuningGamesHad t, {List<int> speedPct = const [100, 100]}) => HadV2Config(
    HadConfig.fromTuning(t, t.speedLevel),
    goal: t.goal,
    starEaten: List.unmodifiable(t.starEaten),
    aiFill: List.unmodifiable(t.aiFill),
    aiMiss: List.unmodifiable(t.aiMiss),
    speedPct: List.unmodifiable(speedPct),
  );

  final HadConfig base;

  /// 2 at the table; 1 = GTT v1 (snake A alone), used to replay `vectors/gtt/had.json`.
  final int seats;

  /// Food that wins; 0 = no goal (GTT).
  final int goal;
  final List<int> starEaten, aiFill, aiMiss;

  /// Speed of the snakes of seats A and B in percent (fair play, spec v3): a snake steps every
  /// `ceil(interval × 100 / speedPct)` ticks; 100 = GTT.
  final List<int> speedPct;

  /// Ticks between two steps of the snake of [seat] at [interval].
  int stepTicks(Seat seat, int interval) {
    final pct = speedPct[seat == Seat.a ? 0 : 1];
    return (interval * 100 + pct - 1) ~/ pct;
  }
}

/// One snake: GTT's per-player fields plus `crash`.
class Snake {
  const Snake({
    required this.body,
    required this.dir,
    required this.next,
    required this.t,
    required this.interval,
    required this.score,
    required this.eaten,
    required this.crash,
  });

  /// Head first.
  final List<Cell> body;
  final int dir, next, t, interval, score, eaten;
  final bool crash;

  Cell get head => body.first;

  Snake withNext(int d) =>
      Snake(body: body, dir: dir, next: d, t: t, interval: interval, score: score, eaten: eaten, crash: crash);

  Map<String, Object?> toJson() => {
    'body': [
      for (final c in body) [c.$1, c.$2],
    ],
    'dir': dir,
    'next': next,
    't': t,
    'interval': interval,
    'score': score,
    'eaten': eaten,
    'crash': crash,
  };
}

class HadV2State {
  const HadV2State({
    required this.config,
    required this.a,
    required this.b,
    required this.food,
    required this.over,
    required this.rng,
  });

  final HadV2Config config;
  final Snake a;

  /// Null with `seats: 1`.
  final Snake? b;
  final Cell food;
  final bool over;
  final int rng;

  Snake? snake(Seat s) => s == Seat.a ? a : b;
  List<Snake> get snakes => [a, ?b];

  HadV2State copyWith({Snake? a, Snake? b, bool? over}) =>
      HadV2State(config: config, a: a ?? this.a, b: b ?? this.b, food: food, over: over ?? this.over, rng: rng);

  Map<String, Object?> toJson() => {
    'a': a.toJson(),
    if (b != null) 'b': b!.toJson(),
    'food': [food.$1, food.$2],
    'over': over,
    'rng': rng,
  };
}

enum HadOp { turn, tick, timeout }

/// `{by: a|b, op: turn, dir}`, `{by: clock, op: tick, n}` or `{by: timeout}`; `dir` in seat A coordinates.
class HadV2Action {
  const HadV2Action.turn(Seat this.by, this.dir) : op = HadOp.turn, n = 0;
  const HadV2Action.tick(this.n) : by = null, op = HadOp.tick, dir = 0;
  const HadV2Action.timeout() : by = null, op = HadOp.timeout, dir = 0, n = 0;

  final Seat? by;
  final HadOp op;
  final int dir, n;

  Map<String, Object?> toJson() => switch (op) {
    HadOp.turn => {'by': by!.id, 'op': 'turn', 'dir': dir},
    HadOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    HadOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is HadV2Action && other.by == by && other.op == op && other.dir == dir && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, dir, n);

  @override
  String toString() => toJson().toString();
}

class HadV2Result extends TableResult {
  HadV2Result(this.s);

  final HadV2State s;

  @override
  int get scoreA => s.a.eaten;
  @override
  int get scoreB => s.b?.eaten ?? 0;

  @override
  Seat? get winner {
    final ca = s.a.crash, cb = s.b?.crash ?? false;
    if (ca != cb) return ca ? Seat.b : Seat.a;
    return scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);
  }

  @override
  int get stars {
    if (winner != Seat.a) return 0;
    final se = s.config.starEaten;
    return se.length < 2 ? 1 : (scoreA >= se[0] ? 3 : (scoreA >= se[1] ? 2 : 1));
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'length': {'a': s.a.body.length, 'b': s.b?.body.length ?? 0},
  };
}
