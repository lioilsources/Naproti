import 'package:table_api/table_api.dart';

/// Kdo dřív state, actions and result, specs/games/kdodriv.md version 2. Pure Dart: no Flutter (a test checks it).

const kdodrivKinds = ['wake', 'find', 'count'];
const kdodrivPhases = ['ready', 'go', 'done'];

/// Where the marbles of a count challenge lie (spec "Naproti"): [n] different slots of a [cols] × [rows] grid,
/// each with a jitter of −20..20 percent of a slot. Deterministic from [look], the same for both halves.
List<({int slot, int jx, int jy})> kdodrivMarbles(int look, int n, int cols, int rows) {
  final r = Prng(look);
  final slots = r.shuffle([for (var i = 0; i < cols * rows; i++) i]);
  return [
    for (var i = 0; i < n && i < slots.length; i++) (slot: slots[i], jx: r.nextInt(41) - 20, jy: r.nextInt(41) - 20),
  ];
}

class KdodrivConfig {
  const KdodrivConfig({
    this.rounds = 7,
    this.extraRounds = 3,
    this.kinds = const [0, 1, 2],
    this.waitMin = 15,
    this.waitMax = 45,
    this.goTicks = 80,
    this.showTicks = 20,
    this.cells = 9,
    this.animals = 8,
    this.countMin = 2,
    this.countMax = 9,
    this.choices = 4,
    this.aiErrorPct = const [30, 20, 12, 6, 2],
    this.starLead = const [4, 2],
    this.delay = const [0, 0],
  });

  factory KdodrivConfig.fromJson(Map<String, Object?> j) {
    const d = KdodrivConfig();
    int i(String k, int v) => j[k] as int? ?? v;
    List<int> l(String k, List<int> v) => (j[k] as List?)?.cast<int>() ?? v;
    final c = KdodrivConfig(
      rounds: i('rounds', d.rounds),
      extraRounds: i('extraRounds', d.extraRounds),
      kinds: l('kinds', d.kinds),
      waitMin: i('waitMin', d.waitMin),
      waitMax: i('waitMax', d.waitMax),
      goTicks: i('goTicks', d.goTicks),
      showTicks: i('showTicks', d.showTicks),
      cells: i('cells', d.cells),
      animals: i('animals', d.animals),
      countMin: i('countMin', d.countMin),
      countMax: i('countMax', d.countMax),
      choices: i('choices', d.choices),
      aiErrorPct: l('aiErrorPct', d.aiErrorPct),
      starLead: l('starLead', d.starLead),
      delay: l('delay', d.delay),
    );
    if (c.kinds.isEmpty || c.kinds.any((k) => k < 0 || k > 2) || c.waitMin < 1 || c.waitMax < c.waitMin) {
      throw ArgumentError.value(j, 'config', 'kinds 0..2, 1 ≤ waitMin ≤ waitMax');
    }
    if (c.animals < 2 || c.cells < 2 || c.choices < 2 || c.countMin < 1 || c.countMax < c.countMin) {
      throw ArgumentError.value(j, 'config', 'animals, cells, choices ≥ 2; 1 ≤ countMin ≤ countMax');
    }
    return c;
  }

  final int rounds, extraRounds, waitMin, waitMax, goTicks, showTicks, cells, animals, countMin, countMax, choices;
  final List<int> kinds, aiErrorPct, starLead;

  /// Ticks of `go` before seat A, B sees the challenge (fair play, spec v2); 0 = at once.
  final List<int> delay;

  int delayOf(Seat s) => delay[s == Seat.a ? 0 : 1];

  Map<String, Object?> toJson() => {
    'rounds': rounds,
    'extraRounds': extraRounds,
    'kinds': kinds,
    'waitMin': waitMin,
    'waitMax': waitMax,
    'goTicks': goTicks,
    'showTicks': showTicks,
    'cells': cells,
    'animals': animals,
    'countMin': countMin,
    'countMax': countMax,
    'choices': choices,
    'aiErrorPct': aiErrorPct,
    'starLead': starLead,
    'delay': delay,
  };
}

class KdodrivState {
  const KdodrivState({
    required this.config,
    required this.round,
    required this.extra,
    required this.kind,
    required this.phase,
    required this.left,
    required this.grid,
    required this.target,
    required this.count,
    required this.options,
    required this.look,
    required this.scoreA,
    required this.scoreB,
    required this.lastSeat,
    required this.lastPick,
    required this.outcome,
    required this.tick,
    required this.over,
    required this.rng,
  });

  final KdodrivConfig config;
  final int round, extra, left, target, count, look, scoreA, scoreB, lastPick, tick, rng;

  /// Index into [kdodrivKinds] and [kdodrivPhases].
  final int kind, phase;
  final List<int> grid, options;
  final Seat? lastSeat;

  /// `win`, `wrong`, `early` or `none`.
  final String outcome;
  final bool over;

  String get kindId => kdodrivKinds[kind];
  bool get ready => phase == 0;
  bool get go => phase == 1;
  bool get done => phase == 2;

  /// Whether [seat] sees the challenge: in `go` once its `delay` ticks have passed (spec v2).
  bool seesGo(Seat seat) => go && config.goTicks - left >= config.delayOf(seat);

  /// Whether [seat] still waits for the challenge: `ready`, or `go` not shown to it yet.
  bool waits(Seat seat) => ready || (go && !seesGo(seat));
  int scoreOf(Seat s) => s == Seat.a ? scoreA : scoreB;

  /// Number of things a seat can tap in this challenge.
  int get picks => switch (kind) {
    0 => 1,
    1 => grid.length,
    _ => options.length,
  };

  /// The right pick once the challenge shows.
  int get answer => switch (kind) {
    0 => 0,
    1 => grid.indexOf(target),
    _ => options.indexOf(count),
  };

  Map<String, Object?> toJson() => {
    'round': round,
    'extra': extra,
    'kind': kindId,
    'phase': kdodrivPhases[phase],
    'left': left,
    'grid': grid,
    'target': target,
    'count': count,
    'options': options,
    'look': look,
    'score': {'a': scoreA, 'b': scoreB},
    'last': {'seat': lastSeat?.id ?? '', 'pick': lastPick, 'outcome': outcome},
    'tick': tick,
    'over': over,
    'rng': rng,
  };

  KdodrivState copy({
    int? round,
    int? extra,
    int? phase,
    int? left,
    int? scoreA,
    int? scoreB,
    (Seat?, int, String)? last,
    int? tick,
    bool? over,
  }) => KdodrivState(
    config: config,
    round: round ?? this.round,
    extra: extra ?? this.extra,
    kind: kind,
    phase: phase ?? this.phase,
    left: left ?? this.left,
    grid: grid,
    target: target,
    count: count,
    options: options,
    look: look,
    scoreA: scoreA ?? this.scoreA,
    scoreB: scoreB ?? this.scoreB,
    lastSeat: last == null ? lastSeat : last.$1,
    lastPick: last?.$2 ?? lastPick,
    outcome: last?.$3 ?? outcome,
    tick: tick ?? this.tick,
    over: over ?? this.over,
    rng: rng,
  );
}

enum KdodrivOp { tap, tick, timeout }

/// `{by: a|b, op: tap, pick}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class KdodrivAction {
  const KdodrivAction.tap(Seat this.by, this.pick) : op = KdodrivOp.tap, n = 0;
  const KdodrivAction.tick(this.n) : by = null, op = KdodrivOp.tick, pick = -1;
  const KdodrivAction.timeout() : by = null, op = KdodrivOp.timeout, pick = -1, n = 0;

  final Seat? by;
  final KdodrivOp op;
  final int pick, n;

  Map<String, Object?> toJson() => switch (op) {
    KdodrivOp.tap => {'by': by!.id, 'op': 'tap', 'pick': pick},
    KdodrivOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    KdodrivOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is KdodrivAction && other.by == by && other.op == op && other.pick == pick && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, pick, n);

  @override
  String toString() => toJson().toString();
}

class KdodrivResult extends TableResult {
  KdodrivResult(this.scoreA, this.scoreB, this.rounds, this.starLead);

  @override
  final int scoreA, scoreB;
  final int rounds;
  final List<int> starLead;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars {
    final d = scoreA - scoreB;
    if (d < 0) return 0;
    if (d == 0) return 1;
    return d >= starLead[0] ? 3 : (d >= starLead[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rounds': rounds};
}
