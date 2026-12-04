import 'package:table_api/table_api.dart';

import 'search.dart';

/// Halma for two, specs/games/halma.md version 1. Pure Dart: no Flutter here (a test checks it).

/// The eight directions in the order the spec fixes for paths.
const halmaDirs = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)];

class HalmaConfig {
  const HalmaConfig({
    this.size = 8,
    this.corner = 4,
    this.aiDepth = const [1, 1, 2, 2, 3],
    this.aiErrorPct = const [40, 20, 8, 0, 0],
    this.aiNodes = 4000,
    this.fastPlies = 80,
    this.maxPlies = 240,
    this.squatPlies = 60,
    this.board,
  });

  factory HalmaConfig.fromJson(Map<String, Object?> j) => HalmaConfig(
    size: j['size'] as int? ?? 8,
    corner: j['corner'] as int? ?? 4,
    aiDepth: (j['aiDepth'] as List?)?.cast<int>() ?? const [1, 1, 2, 2, 3],
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 20, 8, 0, 0],
    aiNodes: j['aiNodes'] as int? ?? 4000,
    fastPlies: j['fastPlies'] as int? ?? 80,
    maxPlies: j['maxPlies'] as int? ?? 240,
    squatPlies: j['squatPlies'] as int? ?? 60,
    board: j['board'] as String?,
  );

  final int size, corner, aiNodes, fastPlies, maxPlies, squatPlies;
  final List<int> aiDepth, aiErrorPct;

  /// A custom start for tests and the tutorial; null = the two corner triangles.
  final String? board;

  Map<String, Object?> toJson() => {
    'size': size,
    'corner': corner,
    'aiDepth': aiDepth,
    'aiErrorPct': aiErrorPct,
    'aiNodes': aiNodes,
    'fastPlies': fastPlies,
    'maxPlies': maxPlies,
    'squatPlies': squatPlies,
    'board': ?board,
  };
}

/// Board geometry: squares by rows from seat B's edge, distances to each seat's goal corner.
class HalmaGeo {
  HalmaGeo(this.n, this.corner);

  final int n, corner;

  int row(int sq) => sq ~/ n;
  int col(int sq) => sq % n;
  int at(int r, int c) => r < 0 || c < 0 || r >= n || c >= n ? -1 : r * n + c;

  /// Distance of [sq] to [seat]'s goal corner (0 in the corner).
  int dist(Seat seat, int sq) => seat == Seat.a ? row(sq) + (n - 1 - col(sq)) : (n - 1 - row(sq)) + col(sq);
  bool inGoal(Seat seat, int sq) => dist(seat, sq) < corner;
  List<int> goal(Seat seat) => [
    for (var i = 0; i < n * n; i++)
      if (inGoal(seat, i)) i,
  ];
}

class HalmaState {
  const HalmaState({
    required this.config,
    required this.board,
    required this.turn,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final HalmaConfig config;

  /// `size²` characters: `a`, `b`, `.`; row 0 is seat B's edge.
  final String board;
  final Seat turn;
  final int plies;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  HalmaGeo get geo => HalmaGeo(config.size, config.corner);
  List<int> piecesOf(Seat seat) => [
    for (var i = 0; i < board.length; i++)
      if (board[i] == seat.id) i,
  ];

  HalmaState copy({String? board, Seat? turn, int? plies, bool? over, Seat? winner}) => HalmaState(
    config: config,
    board: board ?? this.board,
    turn: turn ?? this.turn,
    plies: plies ?? this.plies,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng,
  );
}

/// `{by, from, to}` or `{by: timeout}`.
class HalmaAction {
  const HalmaAction(Seat this.by, this.from, this.to);
  const HalmaAction.timeout() : by = null, from = -1, to = -1;

  final Seat? by;
  final int from, to;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'from': from, 'to': to};

  @override
  bool operator ==(Object other) => other is HalmaAction && other.by == by && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(by, from, to);

  @override
  String toString() => toJson().toString();
}

class HalmaResult extends TableResult {
  HalmaResult(this.winner, this.scoreA, this.scoreB, this.plies, this.fastPlies);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int plies, fastPlies;

  @override
  int get stars => switch (winner) {
    Seat.a => plies <= fastPlies ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}

class HalmaRules extends TableRules<HalmaState, HalmaAction, HalmaResult> {
  @override
  String get id => 'halma';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  HalmaState init(Map<String, Object?> config, int seed) {
    final c = HalmaConfig.fromJson(config);
    final g = HalmaGeo(c.size, c.corner);
    final board =
        c.board ??
        [
          for (var i = 0; i < c.size * c.size; i++) g.inGoal(Seat.b, i) ? 'a' : (g.inGoal(Seat.a, i) ? 'b' : '.'),
        ].join();
    if (board.length != c.size * c.size) throw ArgumentError('halma board must have ${c.size * c.size} squares');
    return HalmaState(
      config: c,
      board: board,
      turn: Seat.a,
      plies: 0,
      over: false,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(HalmaState s) => s.over ? null : s.turn;

  @override
  List<HalmaAction> legalActions(HalmaState s, Seat seat) => s.over || seat != s.turn
      ? const []
      : [for (final (f, t) in HalmaMoves(s.geo).all(cellsOf(s.board), seat)) HalmaAction(seat, f, t)];

  /// The board as codes for the search: 0 empty, 1 seat A, 2 seat B.
  static List<int> cellsOf(String board) => [for (var i = 0; i < board.length; i++) _code(board[i])];
  static int _code(String ch) => ch == 'a' ? 1 : (ch == 'b' ? 2 : 0);

  /// The path the piece takes from [from] to [to] (spec "Akce"): a step or the shortest jump chain.
  static List<int> path(HalmaState s, int from, int to) => HalmaMoves(s.geo).path(cellsOf(s.board), from, to);

  @override
  HalmaState apply(HalmaState s, HalmaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _endByCount(s);
    if (a.by != s.turn || !legalActions(s, s.turn).contains(a)) throw IllegalAction(id, a.toJson());
    final b = s.board.split('');
    b[a.to] = b[a.from];
    b[a.from] = '.';
    final board = b.join();
    final cells = cellsOf(board);
    final moves = HalmaMoves(s.geo);
    final plies = s.plies + 1;
    final w = moves.winner(cells, a.by!, squat: plies >= s.config.squatPlies);
    if (w != null) return s.copy(board: board, plies: plies, over: true, winner: w);
    final moved = s.copy(board: board, plies: plies);
    if (plies >= s.config.maxPlies) return _endByCount(moved);
    final other = a.by!.other;
    if (moves.all(cells, other).isNotEmpty) return moved.copy(turn: other);
    if (moves.all(cells, a.by!).isNotEmpty) return moved;
    return _endByCount(moved);
  }

  /// Own pieces of [seat] in its goal.
  static int homeCount(HalmaState s, Seat seat) => [
    for (final i in s.piecesOf(seat))
      if (s.geo.inGoal(seat, i)) i,
  ].length;

  /// Timeout, ply limit or nobody can move: more own pieces in the goal wins (spec "Konec").
  HalmaState _endByCount(HalmaState s) {
    final a = homeCount(s, Seat.a), b = homeCount(s, Seat.b);
    final w = a > b ? Seat.a : (b > a ? Seat.b : null);
    return HalmaState(
      config: s.config,
      board: s.board,
      turn: s.turn,
      plies: s.plies,
      over: true,
      winner: w,
      rng: s.rng,
    );
  }

  @override
  HalmaResult? result(HalmaState s) =>
      s.over ? HalmaResult(s.winner, homeCount(s, Seat.a), homeCount(s, Seat.b), s.plies, s.config.fastPlies) : null;

  @override
  HalmaAction aiAction(HalmaState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return legal[ai.nextInt(legal.length)];
    final (f, t) = HalmaSearch(
      HalmaMoves(s.geo),
      s.config.aiNodes,
      s.config.squatPlies,
    ).best(cellsOf(s.board), seat, s.plies, [for (final a in legal) (a.from, a.to)], s.config.aiDepth[level - 1]);
    return HalmaAction(seat, f, t);
  }

  @override
  List<GameEvent> events(HalmaState prev, HalmaAction a, HalmaState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final p = path(prev, a.from, a.to);
    final jumps = HalmaMoves(prev.geo).isStep(a.from, a.to) ? 0 : p.length - 1;
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, pieces: [a.from], cells: p),
    ];
    if (jumps >= 2) out.add(GameEvent(GameEventType.streak, seat: seat, cells: p, detail: '$jumps'));
    final g = prev.geo;
    if (g.inGoal(seat, a.to) && !g.inGoal(seat, a.from)) {
      out.add(GameEvent(GameEventType.scored, seat: seat, cells: [a.to]));
    }
    if (next.over) return [...out, _endEvent(next)];
    final missing = HalmaMoves(g).missing(cellsOf(next.board), seat, squat: next.plies >= next.config.squatPlies);
    if (missing >= 1 && missing <= 2) out.add(GameEvent(GameEventType.nearWin, seat: seat));
    if (next.turn == seat) out.add(GameEvent(GameEventType.blocked, seat: seat));
    out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(HalmaState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(HalmaState s, HalmaAction action) {
    if (action.by == null) return HintReason.generic;
    final g = s.geo;
    if (g.inGoal(action.by!, action.to) && !g.inGoal(action.by!, action.from)) return HintReason.score;
    final jump = !HalmaMoves(g).isStep(action.from, action.to);
    return jump && path(s, action.from, action.to).length >= 3 ? HintReason.develop : HintReason.generic;
  }

  @override
  Map<String, Object?> view(HalmaState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  HalmaAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const HalmaAction.timeout();
    return HalmaAction(Seat.fromId(json['by'] as String), json['from'] as int, json['to'] as int);
  }

  @override
  Map<String, Object?> actionToJson(HalmaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(HalmaState s) => {
    'board': s.board,
    'turn': s.turn.id,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
