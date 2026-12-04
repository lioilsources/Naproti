import 'package:table_api/table_api.dart';

import 'solver.dart';

/// specs/games/posuvne.md, version 2: two seats race on their own copies of one shuffle. The shuffle and the
/// moves are GTT's single-player rules (rules.dart, 4 × 4) on an n × n board. Pure Dart: no Flutter.

class PosuvneTableConfig {
  const PosuvneTableConfig({
    required this.size,
    required this.shuffle,
    this.aiErrorPct = const [0, 0, 0, 0, 0],
    this.aiBudget = 0,
    this.nearDist = 0,
  });

  factory PosuvneTableConfig.fromJson(Map<String, Object?> j) => PosuvneTableConfig(
    size: j['size'] as int,
    shuffle: j['shuffle'] as int,
    aiErrorPct: List.unmodifiable(((j['aiErrorPct'] as List?) ?? const [0, 0, 0, 0, 0]).cast<int>()),
    aiBudget: (j['aiBudget'] as int?) ?? 0,
    nearDist: (j['nearDist'] as int?) ?? 0,
  );

  final int size, shuffle, aiBudget, nearDist;
  final List<int> aiErrorPct;
}

class PosuvneTableState {
  const PosuvneTableState({
    required this.config,
    required this.tilesA,
    required this.tilesB,
    required this.movesA,
    required this.movesB,
    required this.par,
    required this.winner,
    required this.over,
    required this.rng,
  });

  final PosuvneTableConfig config;
  final List<int> tilesA, tilesB;
  final int movesA, movesB, par, rng;

  /// The seat that solved its puzzle first; null while nobody did (and after a timeout).
  final Seat? winner;
  final bool over;

  int get size => config.size;
  List<int> tilesOf(Seat s) => s == Seat.a ? tilesA : tilesB;
  int movesOf(Seat s) => s == Seat.a ? movesA : movesB;
  int distanceOf(Seat s) => boardDistance(tilesOf(s), size);

  PosuvneTableState copyWith({
    List<int>? tilesA,
    List<int>? tilesB,
    int? movesA,
    int? movesB,
    Seat? winner,
    bool? over,
  }) => PosuvneTableState(
    config: config,
    tilesA: tilesA ?? this.tilesA,
    tilesB: tilesB ?? this.tilesB,
    movesA: movesA ?? this.movesA,
    movesB: movesB ?? this.movesB,
    par: par,
    winner: winner ?? this.winner,
    over: over ?? this.over,
    rng: rng,
  );

  Map<String, Object?> toJson() => {
    'size': size,
    'tiles': {'a': tilesA, 'b': tilesB},
    'moves': {'a': movesA, 'b': movesB},
    'par': par,
    'winner': winner?.id ?? '',
    'over': over,
    'rng': rng,
  };
}

/// `{by: a|b, tile}` or `{by: timeout}`.
class PosuvneTableAction {
  const PosuvneTableAction(Seat this.by, this.tile);
  const PosuvneTableAction.timeout() : by = null, tile = 0;

  /// Null for the timeout.
  final Seat? by;
  final int tile;

  bool get isTimeout => by == null;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'tile': tile};

  @override
  bool operator ==(Object other) => other is PosuvneTableAction && other.by == by && other.tile == tile;

  @override
  int get hashCode => Object.hash(by, tile);

  @override
  String toString() => toJson().toString();
}

/// GTT's points for a solved puzzle: `max(100, 1000 − 10 × max(0, moves − par))`.
int posuvnePoints(int moves, int par) {
  final over = moves - par > 0 ? moves - par : 0;
  return 1000 - 10 * over > 100 ? 1000 - 10 * over : 100;
}

class PosuvneTableResult extends TableResult {
  PosuvneTableResult({required this.winner, required this.movesA, required this.movesB, required this.par});

  @override
  final Seat? winner;
  final int movesA, movesB, par;

  @override
  int get scoreA => winner == Seat.a ? posuvnePoints(movesA, par) : 0;
  @override
  int get scoreB => winner == Seat.b ? posuvnePoints(movesB, par) : 0;

  /// GTT's stars for seat A: solved first within par 3, within 2 × par 2, else 1; otherwise 0.
  @override
  int get stars {
    if (winner != Seat.a) return 0;
    return movesA <= par
        ? 3
        : movesA <= 2 * par
        ? 2
        : 1;
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'moves': {'a': movesA, 'b': movesB},
    'par': par,
  };
}

class PosuvneTable extends TableRules<PosuvneTableState, PosuvneTableAction, PosuvneTableResult> {
  @override
  String get id => 'posuvne';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  PosuvneTableState init(Map<String, Object?> config, int seed) => start(PosuvneTableConfig.fromJson(config), seed);

  PosuvneTableState start(PosuvneTableConfig c, int seed) {
    if (c.size < 2) throw ArgumentError.value(c.size, 'size');
    final sh = shuffleBoard(c.size, c.shuffle < 0 ? 0 : c.shuffle, seed);
    final tiles = List<int>.unmodifiable(sh.tiles);
    return PosuvneTableState(
      config: c,
      tilesA: tiles,
      tilesB: tiles,
      movesA: 0,
      movesB: 0,
      par: sh.par,
      winner: null,
      over: false,
      rng: sh.rng,
    );
  }

  @override
  Seat? toMove(PosuvneTableState s) => null;

  @override
  List<PosuvneTableAction> legalActions(PosuvneTableState s, Seat seat) =>
      s.over ? const [] : [for (final t in movableTiles(s.tilesOf(seat), s.size)) PosuvneTableAction(seat, t)];

  @override
  PosuvneTableState apply(PosuvneTableState s, PosuvneTableAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.isTimeout) return s.copyWith(over: true);
    final seat = a.by!;
    final t = s.tilesOf(seat);
    final gap = t.indexOf(0);
    final p = t.indexOf(a.tile);
    if (a.tile == 0 || p < 0 || !neighboursOf(gap, s.size).contains(p)) throw IllegalAction(id, a.toJson());
    final next = [...t];
    next[gap] = a.tile;
    next[p] = 0;
    final tiles = List<int>.unmodifiable(next);
    final solved = isSolvedBoard(tiles);
    final moved = seat == Seat.a
        ? s.copyWith(tilesA: tiles, movesA: s.movesA + 1)
        : s.copyWith(tilesB: tiles, movesB: s.movesB + 1);
    return solved ? moved.copyWith(winner: seat, over: true) : moved;
  }

  /// Level L: `ai.nextInt(100) < aiErrorPct[L−1]` → a random legal move `legal[ai.nextInt(len)]`, otherwise the
  /// solver's move (IDA*, `aiBudget` nodes), falling back to the greedy move.
  @override
  PosuvneTableAction aiAction(PosuvneTableState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    final err = s.config.aiErrorPct[(level - 1).clamp(0, s.config.aiErrorPct.length - 1)];
    if (ai.nextInt(100) < err) return legal[ai.nextInt(legal.length)];
    return PosuvneTableAction(seat, bestTile(s, seat));
  }

  /// The tile the solver moves next for [seat] (also the hint); no randomness.
  int bestTile(PosuvneTableState s, Seat seat) {
    final t = s.tilesOf(seat);
    return optimalMove(t, s.size, s.config.aiBudget) ?? greedyMove(t, s.size);
  }

  @override
  PosuvneTableResult? result(PosuvneTableState s) =>
      s.over ? PosuvneTableResult(winner: s.winner, movesA: s.movesA, movesB: s.movesB, par: s.par) : null;

  @override
  List<GameEvent> events(PosuvneTableState prev, PosuvneTableAction a, PosuvneTableState next) {
    if (a.isTimeout) return const [GameEvent(GameEventType.draw)];
    final seat = a.by!;
    final from = prev.tilesOf(seat).indexOf(a.tile), to = prev.tilesOf(seat).indexOf(0);
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, pieces: [a.tile], cells: [from, to]),
    ];
    final d0 = prev.distanceOf(seat), d1 = next.distanceOf(seat), near = next.config.nearDist;
    if (d1 > 0 && d1 <= near && d0 > near) out.add(GameEvent(GameEventType.nearWin, seat: seat));
    if (next.winner == seat) out.add(GameEvent(GameEventType.won, seat: seat));
    return out;
  }

  @override
  HintReason explain(PosuvneTableState s, PosuvneTableAction action) {
    if (action.isTimeout) return HintReason.generic;
    final t = [...s.tilesOf(action.by!)];
    final p = t.indexOf(action.tile), gap = t.indexOf(0);
    if (p < 0 || !neighboursOf(gap, s.size).contains(p)) return HintReason.generic;
    t[gap] = action.tile;
    t[p] = 0;
    return isSolvedBoard(t) ? HintReason.score : HintReason.develop;
  }

  @override
  Map<String, Object?> view(PosuvneTableState s, Seat? seat) => s.toJson();

  @override
  PosuvneTableAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const PosuvneTableAction.timeout(),
    final by => PosuvneTableAction(Seat.fromId(by as String), json['tile'] as int),
  };

  @override
  Map<String, Object?> actionToJson(PosuvneTableAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PosuvneTableState s) => s.toJson();
}
