import 'package:table_api/table_api.dart';

/// Mankala (Kalah 2×6), specs/games/mankala.md version 2. Pure Dart: no Flutter here (a test checks it).

/// Pits 0–5 are A's (left to right), 6 A's store, 7–12 B's (right to left from A), 13 B's store.
const mankalaCells = 14;
const storeA = 6;
const storeB = 13;

int storeOf(Seat seat) => seat == Seat.a ? storeA : storeB;
Seat? ownerOf(int cell) => cell < storeA ? Seat.a : (cell > storeA && cell < storeB ? Seat.b : null);
int opposite(int pit) => 12 - pit;
List<int> pitsOf(Seat seat) => seat == Seat.a ? const [0, 1, 2, 3, 4, 5] : const [7, 8, 9, 10, 11, 12];

class MankalaConfig {
  const MankalaConfig({
    this.stones = 4,
    this.aiDepth = const [1, 2, 4, 6, 8],
    this.aiErrorPct = const [35, 20, 10, 4, 0],
    this.aiNodes = 20000,
    this.starMargin = 10,
    this.fewerA = 0,
    this.fewerB = 0,
  });

  factory MankalaConfig.fromJson(Map<String, Object?> j) => MankalaConfig(
    stones: j['stones'] as int? ?? 4,
    aiDepth: (j['aiDepth'] as List?)?.cast<int>() ?? const [1, 2, 4, 6, 8],
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [35, 20, 10, 4, 0],
    aiNodes: j['aiNodes'] as int? ?? 20000,
    starMargin: j['starMargin'] as int? ?? 10,
    fewerA: j['fewerA'] as int? ?? 0,
    fewerB: j['fewerB'] as int? ?? 0,
  );

  final int stones;
  final List<int> aiDepth, aiErrorPct;
  final int aiNodes, starMargin;

  /// Fér hra (spec v2): stones fewer in each pit of seat A or B at the start; a pit keeps at least one.
  final int fewerA, fewerB;

  int stonesOf(Seat seat) {
    final n = stones - (seat == Seat.a ? fewerA : fewerB);
    return n < 1 ? 1 : n;
  }

  Map<String, Object?> toJson() => {
    'stones': stones,
    'aiDepth': aiDepth,
    'aiErrorPct': aiErrorPct,
    'aiNodes': aiNodes,
    'starMargin': starMargin,
    if (fewerA != 0) 'fewerA': fewerA,
    if (fewerB != 0) 'fewerB': fewerB,
  };
}

class MankalaState {
  const MankalaState({
    required this.config,
    required this.pits,
    required this.turn,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final MankalaConfig config;

  /// 14 counts in seat A coordinates (see [mankalaCells]).
  final List<int> pits;
  final Seat turn;
  final int plies;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int get total => pits.fold(0, (a, b) => a + b);
  int store(Seat seat) => pits[storeOf(seat)];
  int side(Seat seat) => pitsOf(seat).fold(0, (a, p) => a + pits[p]);
}

/// `{by, pit}` or `{by: timeout}`.
class MankalaAction {
  const MankalaAction(Seat this.by, this.pit);
  const MankalaAction.timeout() : by = null, pit = -1;

  final Seat? by;
  final int pit;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'pit': pit};

  @override
  bool operator ==(Object other) => other is MankalaAction && other.by == by && other.pit == pit;

  @override
  int get hashCode => Object.hash(by, pit);

  @override
  String toString() => toJson().toString();
}

class MankalaResult extends TableResult {
  MankalaResult(this.winner, this.scoreA, this.scoreB, this.plies, this.starMargin);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int plies, starMargin;

  @override
  int get stars => switch (winner) {
    Seat.a => scoreA - scoreB >= starMargin ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}

/// What one sowing did: where the stones fell, the capture, the extra turn and the end sweep.
class Sowing {
  const Sowing(this.pits, this.path, this.captured, this.extra, this.sweep);

  /// Counts after the move (capture and sweep included).
  final List<int> pits;

  /// Cells that got a stone, in order.
  final List<int> path;

  /// The opposite pit taken, or −1.
  final int captured;
  final bool extra;

  /// Pits emptied into their owner's store at the end, with their counts (in order).
  final List<(int, int)> sweep;

  bool get ends => sweep.isNotEmpty || _sideEmpty(pits, Seat.a) || _sideEmpty(pits, Seat.b);
}

bool _sideEmpty(List<int> pits, Seat seat) => pitsOf(seat).every((p) => pits[p] == 0);

/// Sows pit [pit] of [seat] on [pits] (spec "Průběh" 1–5); the pit must be the seat's own and not empty.
Sowing sow(List<int> pits, Seat seat, int pit) {
  final b = List<int>.of(pits);
  var n = b[pit];
  b[pit] = 0;
  final path = <int>[];
  var i = pit;
  final skip = storeOf(seat.other);
  while (n > 0) {
    i = (i + 1) % mankalaCells;
    if (i == skip) continue;
    b[i]++;
    path.add(i);
    n--;
  }
  var captured = -1;
  if (ownerOf(i) == seat && b[i] == 1 && b[opposite(i)] > 0) {
    captured = opposite(i);
    b[storeOf(seat)] += b[captured] + 1;
    b[captured] = 0;
    b[i] = 0;
  }
  final sweep = <(int, int)>[];
  if (_sideEmpty(b, Seat.a) || _sideEmpty(b, Seat.b)) sweep.addAll(sweepAll(b));
  return Sowing(b, path, captured, i == storeOf(seat), sweep);
}

/// Moves every stone left in a pit to its owner's store, in place; returns the emptied pits and counts.
List<(int, int)> sweepAll(List<int> b) {
  final out = <(int, int)>[];
  for (final seat in Seat.values) {
    for (final p in pitsOf(seat)) {
      if (b[p] == 0) continue;
      out.add((p, b[p]));
      b[storeOf(seat)] += b[p];
      b[p] = 0;
    }
  }
  return out;
}

class MankalaRules extends TableRules<MankalaState, MankalaAction, MankalaResult> {
  @override
  String get id => 'mankala';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  MankalaState init(Map<String, Object?> config, int seed) {
    final c = MankalaConfig.fromJson(config);
    return MankalaState(
      config: c,
      pits: [for (var i = 0; i < mankalaCells; i++) i == storeA || i == storeB ? 0 : c.stonesOf(ownerOf(i)!)],
      turn: Seat.a,
      plies: 0,
      over: false,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(MankalaState s) => s.over ? null : s.turn;

  /// Own non-empty pits of [seat], ascending.
  static List<int> moves(List<int> pits, Seat seat) => [
    for (final p in pitsOf(seat))
      if (pits[p] > 0) p,
  ];

  @override
  List<MankalaAction> legalActions(MankalaState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final p in moves(s.pits, seat)) MankalaAction(seat, p)];

  @override
  MankalaState apply(MankalaState s, MankalaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) {
      final b = List<int>.of(s.pits);
      sweepAll(b);
      return _with(s, b, s.turn, s.plies, over: true);
    }
    if (a.by != s.turn || ownerOf(a.pit) != a.by || s.pits[a.pit] == 0) throw IllegalAction(id, a.toJson());
    final w = sow(s.pits, s.turn, a.pit);
    return _with(s, w.pits, w.extra ? s.turn : s.turn.other, s.plies + 1, over: w.ends);
  }

  MankalaState _with(MankalaState s, List<int> pits, Seat turn, int plies, {required bool over}) => MankalaState(
    config: s.config,
    pits: List.unmodifiable(pits),
    turn: turn,
    plies: plies,
    over: over,
    winner: over ? leader(pits) : null,
    rng: s.rng,
  );

  /// The seat with more stones in its store, or null for a tie.
  static Seat? leader(List<int> pits) => pits[storeA] == pits[storeB]
      ? null
      : pits[storeA] > pits[storeB]
      ? Seat.a
      : Seat.b;

  @override
  MankalaResult? result(MankalaState s) =>
      s.over ? MankalaResult(s.winner, s.store(Seat.a), s.store(Seat.b), s.plies, s.config.starMargin) : null;

  /// Evaluation from seat A's side (spec "AI").
  static int evaluate(List<int> pits, bool over) {
    final d = pits[storeA] - pits[storeB];
    if (over) return d == 0 ? 0 : (d > 0 ? 1000 + d : -1000 + d);
    var side = 0;
    for (var p = 0; p < 6; p++) {
      side += pits[p] - pits[p + 7];
    }
    return 4 * d + side;
  }

  @override
  MankalaAction aiAction(MankalaState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return legal[ai.nextInt(legal.length)];
    // Iterative deepening: the best move of the last depth searched completely within the node budget.
    final search = _Search(s.config.aiNodes);
    var order = legal;
    var best = legal.first;
    for (var depth = 1; depth <= s.config.aiDepth[level - 1]; depth++) {
      MankalaAction? bestAt;
      int? bestV;
      for (final a in order) {
        final w = sow(s.pits, seat, a.pit);
        final v = search.value(w.pits, w.extra ? seat : seat.other, w.ends, depth - 1, -100000, 100000);
        if (search.exhausted) break;
        if (bestV == null || (seat == Seat.a ? v > bestV : v < bestV)) {
          bestV = v;
          bestAt = a;
        }
      }
      if (search.exhausted || bestAt == null) break;
      best = bestAt;
      order = [best, ...legal.where((a) => a != best)];
    }
    return best;
  }

  @override
  List<GameEvent> events(MankalaState prev, MankalaAction a, MankalaState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final w = sow(prev.pits, seat, a.pit);
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, pieces: [a.pit], cells: w.path),
    ];
    if (w.captured >= 0) {
      out.add(GameEvent(GameEventType.captured, seat: seat, pieces: [w.captured], cells: [w.path.last, w.captured]));
    }
    if (w.extra) out.add(GameEvent(GameEventType.scored, seat: seat, cells: [storeOf(seat)], detail: 'extra'));
    if (next.over) return [...out, _endEvent(next)];
    final half = next.total;
    if (next.store(seat) * 2 > half && prev.store(seat) * 2 <= half) {
      out.add(GameEvent(GameEventType.nearWin, seat: seat));
    }
    out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(MankalaState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  /// The most stones [seat] could take with one capture on [pits] (the risk of a hint).
  static int bestCapture(List<int> pits, Seat seat) {
    var best = 0;
    for (final p in moves(pits, seat)) {
      final w = sow(pits, seat, p);
      if (w.captured >= 0 && pits[w.captured] > best) best = pits[w.captured];
    }
    return best;
  }

  @override
  HintReason explain(MankalaState s, MankalaAction action) {
    if (action.by == null || s.over) return HintReason.generic;
    final w = sow(s.pits, action.by!, action.pit);
    if (w.captured >= 0) return HintReason.capture;
    if (w.extra) return HintReason.score;
    if (!w.ends && bestCapture(w.pits, action.by!.other) > 2) return HintReason.risk;
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(MankalaState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  MankalaAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const MankalaAction.timeout();
    return MankalaAction(Seat.fromId(json['by'] as String), json['pit'] as int);
  }

  @override
  Map<String, Object?> actionToJson(MankalaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(MankalaState s) => {
    'pits': List<int>.of(s.pits),
    'turn': s.turn.id,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}

/// Alpha-beta over (pits, seat to move) with a node budget; values from seat A's side.
class _Search {
  _Search(this.budget);

  final int budget;
  int nodes = 0;
  bool get exhausted => nodes >= budget;

  int value(List<int> pits, Seat toMove, bool over, int depth, int alpha, int beta) {
    nodes++;
    if (over || depth <= 0 || exhausted) return MankalaRules.evaluate(pits, over);
    final maxing = toMove == Seat.a;
    var v = maxing ? -100000 : 100000;
    for (final p in MankalaRules.moves(pits, toMove)) {
      final w = sow(pits, toMove, p);
      final c = value(w.pits, w.extra ? toMove : toMove.other, w.ends, depth - 1, alpha, beta);
      if (maxing) {
        if (c > v) v = c;
        if (v > alpha) alpha = v;
      } else {
        if (c < v) v = c;
        if (v < beta) beta = v;
      }
      if (alpha >= beta) break;
    }
    return v;
  }
}
