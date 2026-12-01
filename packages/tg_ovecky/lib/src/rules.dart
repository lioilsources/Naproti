import 'package:table_api/table_api.dart';

/// Ovečky a vlk, specs/games/ovecky.md version 1. Pure Dart: no Flutter here (a test checks it).

const oveckySide = 8;
const _sheepStart = [56, 58, 60, 62];
const _wolfStart = [1, 3, 5, 7];

int rowOf(int sq) => sq ~/ oveckySide;
int colOf(int sq) => sq % oveckySide;
int squareAt(int r, int c) => r < 0 || c < 0 || r >= oveckySide || c >= oveckySide ? -1 : r * oveckySide + c;
bool isDark(int sq) => (rowOf(sq) + colOf(sq)).isOdd;

class OveckyConfig {
  const OveckyConfig({
    this.aiDepth = const [1, 2, 4, 6, 8],
    this.aiErrorPct = const [35, 20, 10, 4, 0],
    this.aiNodes = 20000,
    this.fastPlies = 30,
  });

  factory OveckyConfig.fromJson(Map<String, Object?> j) => OveckyConfig(
    aiDepth: (j['aiDepth'] as List?)?.cast<int>() ?? const [1, 2, 4, 6, 8],
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [35, 20, 10, 4, 0],
    aiNodes: j['aiNodes'] as int? ?? 20000,
    fastPlies: j['fastPlies'] as int? ?? 30,
  );

  final List<int> aiDepth, aiErrorPct;
  final int aiNodes, fastPlies;

  Map<String, Object?> toJson() => {
    'aiDepth': aiDepth,
    'aiErrorPct': aiErrorPct,
    'aiNodes': aiNodes,
    'fastPlies': fastPlies,
  };
}

class OveckyState {
  const OveckyState({
    required this.config,
    required this.board,
    required this.turn,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final OveckyConfig config;

  /// 64 characters: `s` sheep, `w` wolf, `.` empty; row 0 is seat B's edge.
  final String board;
  final Seat turn;
  final int plies;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int get wolf => board.indexOf('w');
  List<int> get sheep => [
    for (var i = 0; i < board.length; i++)
      if (board[i] == 's') i,
  ];
}

/// `{by, from, to}` or `{by: timeout}`.
class OveckyAction {
  const OveckyAction(Seat this.by, this.from, this.to);
  const OveckyAction.timeout() : by = null, from = -1, to = -1;

  final Seat? by;
  final int from, to;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'from': from, 'to': to};

  @override
  bool operator ==(Object other) => other is OveckyAction && other.by == by && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(by, from, to);

  @override
  String toString() => toJson().toString();
}

class OveckyResult extends TableResult {
  OveckyResult(this.winner, this.plies, this.fastPlies);

  @override
  final Seat? winner;
  final int plies, fastPlies;

  @override
  int get scoreA => winner == Seat.a ? 1 : 0;
  @override
  int get scoreB => winner == Seat.b ? 1 : 0;
  @override
  int get stars => switch (winner) {
    Seat.a => plies <= fastPlies ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}

class OveckyRules extends TableRules<OveckyState, OveckyAction, OveckyResult> {
  @override
  String get id => 'ovecky';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  OveckyState init(Map<String, Object?> config, int seed) {
    final r = Prng(seed);
    final wolf = _wolfStart[r.nextInt(_wolfStart.length)];
    final b = List.filled(oveckySide * oveckySide, '.');
    for (final s in _sheepStart) {
      b[s] = 's';
    }
    b[wolf] = 'w';
    return OveckyState(
      config: OveckyConfig.fromJson(config),
      board: b.join(),
      turn: Seat.a,
      plies: 0,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(OveckyState s) => s.over ? null : s.turn;

  /// Moves of [seat] on [board], ordered by from then to.
  static List<(int, int)> moves(String board, Seat seat) {
    final out = <(int, int)>[];
    for (var i = 0; i < board.length; i++) {
      final ch = board[i];
      if ((seat == Seat.a && ch != 's') || (seat == Seat.b && ch != 'w')) continue;
      final dirs = seat == Seat.a ? const [(-1, -1), (-1, 1)] : const [(-1, -1), (-1, 1), (1, -1), (1, 1)];
      final targets = <int>[];
      for (final (dr, dc) in dirs) {
        final t = squareAt(rowOf(i) + dr, colOf(i) + dc);
        if (t >= 0 && board[t] == '.') targets.add(t);
      }
      targets.sort();
      for (final t in targets) {
        out.add((i, t));
      }
    }
    return out;
  }

  @override
  List<OveckyAction> legalActions(OveckyState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final (f, t) in moves(s.board, seat)) OveckyAction(seat, f, t)];

  @override
  OveckyState apply(OveckyState s, OveckyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _end(s, null);
    if (a.by != s.turn || !moves(s.board, s.turn).contains((a.from, a.to))) throw IllegalAction(id, a.toJson());
    final b = s.board.split('');
    b[a.to] = b[a.from];
    b[a.from] = '.';
    final next = OveckyState(
      config: s.config,
      board: b.join(),
      turn: s.turn.other,
      plies: s.plies + 1,
      over: false,
      winner: null,
      rng: s.rng,
    );
    final w = winnerOf(next.board, next.turn);
    return w == null ? next : _end(next, w);
  }

  /// The winner on [board] with [toMove] to move, or null while the game goes on (spec "Průběh a konec").
  static Seat? winnerOf(String board, Seat toMove) {
    final wolfRow = rowOf(board.indexOf('w'));
    if (wolfRow == oveckySide - 1 || wolfRow > _lowestSheepRow(board)) return Seat.b;
    if (moves(board, toMove).isEmpty) return toMove == Seat.b ? Seat.a : Seat.b;
    return null;
  }

  OveckyState _end(OveckyState s, Seat? winner) => OveckyState(
    config: s.config,
    board: s.board,
    turn: s.turn,
    plies: s.plies,
    over: true,
    winner: winner,
    rng: s.rng,
  );

  @override
  OveckyResult? result(OveckyState s) => s.over ? OveckyResult(s.winner, s.plies, s.config.fastPlies) : null;

  static int _lowestSheepRow(String board) {
    var r = -1;
    for (var i = 0; i < board.length; i++) {
      if (board[i] == 's' && rowOf(i) > r) r = rowOf(i);
    }
    return r;
  }

  /// The wolf's escape squares: row 7, or any row behind every sheep.
  static bool _escape(String board, int sq) => rowOf(sq) == oveckySide - 1 || rowOf(sq) > _lowestSheepRow(board);

  /// Shortest wolf path to an escape square over empty squares (diagonal steps, sheep stand still; −1 if none)
  /// and the number of squares the wolf can reach.
  static ({int distance, int reach}) wolfPath(String board) {
    final start = board.indexOf('w');
    if (_escape(board, start)) return (distance: 0, reach: 1);
    final dist = {start: 0};
    final queue = [start];
    var best = -1;
    for (var k = 0; k < queue.length; k++) {
      final p = queue[k];
      for (final (dr, dc) in const [(-1, -1), (-1, 1), (1, -1), (1, 1)]) {
        final t = squareAt(rowOf(p) + dr, colOf(p) + dc);
        if (t < 0 || board[t] != '.' || dist.containsKey(t)) continue;
        dist[t] = dist[p]! + 1;
        if (best < 0 && _escape(board, t)) best = dist[t]!;
        queue.add(t);
      }
    }
    return (distance: best, reach: dist.length);
  }

  static int wolfDistance(String board) => wolfPath(board).distance;

  /// Evaluation from the wolf's side (spec "AI").
  static int evaluate(String board, Seat toMove, int plies) {
    final w = winnerOf(board, toMove);
    if (w == Seat.b) return 1000 - plies;
    if (w == Seat.a) return -1000 + plies;
    final path = wolfPath(board);
    var top = oveckySide;
    for (var i = 0; i < board.length; i++) {
      if (board[i] == 's' && rowOf(i) < top) top = rowOf(i);
    }
    final spread = _lowestSheepRow(board) - top;
    final mobility = moves(board, Seat.b).length;
    final base = path.distance < 0 ? -150 + 2 * path.reach : 100 - 10 * path.distance + path.reach;
    return base + 3 * mobility - 4 * spread;
  }

  @override
  OveckyAction aiAction(OveckyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    final err = s.config.aiErrorPct[level - 1];
    if (ai.nextInt(100) < err) return legal[ai.nextInt(legal.length)];
    // Iterative deepening: the best move of the last depth searched completely within the node budget.
    final search = _Search(s.config.aiNodes);
    var order = legal;
    var best = legal.first;
    for (var depth = 1; depth <= s.config.aiDepth[level - 1]; depth++) {
      OveckyAction? bestAt;
      int? bestV;
      for (final a in order) {
        final v = search.value(_play(s.board, a.from, a.to), seat.other, depth - 1, s.plies + 1, -100000, 100000);
        if (search.exhausted) break;
        if (bestV == null || (seat == Seat.b ? v > bestV : v < bestV)) {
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

  static String _play(String board, int from, int to) {
    final b = board.split('');
    b[to] = b[from];
    b[from] = '.';
    return b.join();
  }

  @override
  List<GameEvent> events(OveckyState prev, OveckyAction a, OveckyState next) {
    if (a.by == null) return [_endEvent(next)];
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: a.by, pieces: [a.from], cells: [a.from, a.to]),
    ];
    if (a.by == Seat.a) {
      final before = moves(prev.board, Seat.b).length;
      final after = moves(next.board, Seat.b);
      if (after.length < before) {
        out.add(GameEvent(GameEventType.blocked, seat: Seat.a, cells: [for (final (_, t) in after) t]));
      }
    }
    if (!next.over) {
      final d = wolfDistance(next.board);
      if (a.by == Seat.b && d > 0 && d <= 2) out.add(const GameEvent(GameEventType.nearWin, seat: Seat.b));
      if (a.by == Seat.a && moves(next.board, Seat.b).length == 1) {
        out.add(const GameEvent(GameEventType.nearWin, seat: Seat.a));
      }
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    } else {
      out.add(_endEvent(next));
    }
    return out;
  }

  GameEvent _endEvent(OveckyState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(OveckyState s, OveckyAction action) {
    if (action.by == null) return HintReason.generic;
    final next = _play(s.board, action.from, action.to);
    if (action.by == Seat.a) {
      if (moves(next, Seat.b).length < moves(s.board, Seat.b).length) return HintReason.block;
      return wolfDistance(next) < 0 ? HintReason.safe : HintReason.generic;
    }
    return wolfDistance(next) >= 0 ? HintReason.threat : HintReason.generic;
  }

  @override
  Map<String, Object?> view(OveckyState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  OveckyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const OveckyAction.timeout();
    return OveckyAction(Seat.fromId(json['by'] as String), json['from'] as int, json['to'] as int);
  }

  @override
  Map<String, Object?> actionToJson(OveckyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(OveckyState s) => {
    'board': s.board,
    'turn': s.turn.id,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}

/// Alpha-beta over (board, seat to move) with a node budget; values from the wolf's side.
class _Search {
  _Search(this.budget);

  final int budget;
  int nodes = 0;
  bool get exhausted => nodes >= budget;

  int value(String board, Seat toMove, int depth, int plies, int alpha, int beta) {
    nodes++;
    if (depth <= 0 || exhausted || OveckyRules.winnerOf(board, toMove) != null) {
      return OveckyRules.evaluate(board, toMove, plies);
    }
    final ms = OveckyRules.moves(board, toMove);
    if (toMove == Seat.b) {
      var v = -100000;
      for (final (f, t) in ms) {
        final c = value(OveckyRules._play(board, f, t), Seat.a, depth - 1, plies + 1, alpha, beta);
        if (c > v) v = c;
        if (v > alpha) alpha = v;
        if (alpha >= beta) break;
      }
      return v;
    }
    var v = 100000;
    for (final (f, t) in ms) {
      final c = value(OveckyRules._play(board, f, t), Seat.b, depth - 1, plies + 1, alpha, beta);
      if (c < v) v = c;
      if (v < beta) beta = v;
      if (alpha >= beta) break;
    }
    return v;
  }
}
