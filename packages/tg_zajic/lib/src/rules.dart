import 'package:table_api/table_api.dart';

import 'ai.dart';

/// Zajíc a psi, specs/games/zajic.md version 1. Pure Dart: no Flutter here (a test checks it).

/// Number of points on the board.
const zajicPoints = 11;

/// Grid position (column, row) of each point on a 5 × 5 lattice, row 0 = seat B's end.
/// The board is centrally symmetric: point p and 10 − p sit opposite each other.
const List<(int, int)> zajicGrid = [
  (2, 0), (1, 1), (2, 1), (3, 1), (1, 2), (2, 2), (3, 2), (1, 3), (2, 3), (3, 3), (2, 4), //
];

/// Lines of the board (spec "Stav"): rows, columns, the ends and the diagonals through the centre 5.
const List<List<int>> zajicAdjacency = [
  [1, 2, 3], // 0
  [0, 2, 4, 5], // 1
  [0, 1, 3, 5], // 2
  [0, 2, 5, 6], // 3
  [1, 5, 7], // 4
  [1, 2, 3, 4, 6, 7, 8, 9], // 5
  [3, 5, 9], // 6
  [4, 5, 8, 10], // 7
  [5, 7, 9, 10], // 8
  [5, 6, 8, 10], // 9
  [7, 8, 9], // 10
];

const _houndStart = [7, 9, 10];
const _hareStart = [0, 1, 2, 3];

int zajicRow(int p) => zajicGrid[p].$2;

class ZajicConfig {
  const ZajicConfig({
    this.aiDepth = const [1, 2, 6, 0, 0],
    this.aiErrorPct = const [40, 25, 15, 10, 0],
    this.aiNodes = 40000,
    this.stallLimit = 10,
    this.fastPlies = 30,
  });

  factory ZajicConfig.fromJson(Map<String, Object?> j) => ZajicConfig(
    aiDepth: (j['aiDepth'] as List?)?.cast<int>() ?? const [1, 2, 6, 0, 0],
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 25, 15, 10, 0],
    aiNodes: j['aiNodes'] as int? ?? 40000,
    stallLimit: j['stallLimit'] as int? ?? 10,
    fastPlies: j['fastPlies'] as int? ?? 30,
  );

  final List<int> aiDepth, aiErrorPct;
  final int aiNodes, stallLimit, fastPlies;

  Map<String, Object?> toJson() => {
    'aiDepth': aiDepth,
    'aiErrorPct': aiErrorPct,
    'aiNodes': aiNodes,
    'stallLimit': stallLimit,
    'fastPlies': fastPlies,
  };
}

class ZajicState {
  const ZajicState({
    required this.config,
    required this.board,
    required this.turn,
    required this.plies,
    required this.stall,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final ZajicConfig config;

  /// 11 characters: `p` hound (seat A), `z` hare (seat B), `.` empty.
  final String board;
  final Seat turn;
  final int plies;

  /// Sideways hound moves in a row (spec "Průběh"); at `stallLimit` the hare wins.
  final int stall;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int get hare => board.indexOf('z');
  List<int> get hounds => [
    for (var i = 0; i < zajicPoints; i++)
      if (board[i] == 'p') i,
  ];

  ZajicState copyWith({String? board, Seat? turn, int? plies, int? stall, bool? over, Seat? winner}) => ZajicState(
    config: config,
    board: board ?? this.board,
    turn: turn ?? this.turn,
    plies: plies ?? this.plies,
    stall: stall ?? this.stall,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng,
  );
}

/// `{by, from, to}` or `{by: timeout}`.
class ZajicAction {
  const ZajicAction(Seat this.by, this.from, this.to);
  const ZajicAction.timeout() : by = null, from = -1, to = -1;

  final Seat? by;
  final int from, to;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'from': from, 'to': to};

  @override
  bool operator ==(Object other) => other is ZajicAction && other.by == by && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(by, from, to);

  @override
  String toString() => toJson().toString();
}

class ZajicResult extends TableResult {
  ZajicResult(this.winner, this.plies, this.fastPlies);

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

class ZajicRules extends TableRules<ZajicState, ZajicAction, ZajicResult> {
  @override
  String get id => 'zajic';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  ZajicState init(Map<String, Object?> config, int seed) {
    final r = Prng(seed);
    final hare = _hareStart[r.nextInt(_hareStart.length)];
    final b = List.filled(zajicPoints, '.');
    for (final h in _houndStart) {
      b[h] = 'p';
    }
    b[hare] = 'z';
    return ZajicState(
      config: ZajicConfig.fromJson(config),
      board: b.join(),
      turn: Seat.a,
      plies: 0,
      stall: 0,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(ZajicState s) => s.over ? null : s.turn;

  /// Moves of [seat] on [board], ordered by from then to. Hounds never go to a higher row (backwards).
  static List<(int, int)> moves(String board, Seat seat) {
    final out = <(int, int)>[];
    final piece = seat == Seat.a ? 'p' : 'z';
    for (var i = 0; i < zajicPoints; i++) {
      if (board[i] != piece) continue;
      for (final t in zajicAdjacency[i]) {
        if (board[t] != '.') continue;
        if (seat == Seat.a && zajicRow(t) > zajicRow(i)) continue;
        out.add((i, t));
      }
    }
    return out;
  }

  @override
  List<ZajicAction> legalActions(ZajicState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final (f, t) in moves(s.board, seat)) ZajicAction(seat, f, t)];

  /// The stall counter after a move of [by] from [from] to [to].
  static int stallAfter(int stall, Seat by, int from, int to) =>
      by == Seat.b ? stall : (zajicRow(to) == zajicRow(from) ? stall + 1 : 0);

  @override
  ZajicState apply(ZajicState s, ZajicAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return s.copyWith(over: true);
    if (a.by != s.turn || !moves(s.board, s.turn).contains((a.from, a.to))) throw IllegalAction(id, a.toJson());
    final next = s.copyWith(
      board: play(s.board, a.from, a.to),
      turn: s.turn.other,
      plies: s.plies + 1,
      stall: stallAfter(s.stall, a.by!, a.from, a.to),
    );
    final w = winnerOf(next.board, next.turn, next.stall, s.config.stallLimit);
    return w == null ? next : next.copyWith(over: true, winner: w);
  }

  static String play(String board, int from, int to) {
    final b = board.split('');
    b[to] = b[from];
    b[from] = '.';
    return b.join();
  }

  /// The winner with [toMove] to move, or null while the game goes on (spec "Průběh a konec").
  static Seat? winnerOf(String board, Seat toMove, int stall, int stallLimit) {
    if (escaped(board, board.indexOf('z'))) return Seat.b;
    if (stall >= stallLimit) return Seat.b;
    if (moves(board, toMove).isEmpty) return toMove.other;
    return null;
  }

  static int lastHoundRow(String board) {
    var r = -1;
    for (var i = 0; i < zajicPoints; i++) {
      if (board[i] == 'p' && zajicRow(i) > r) r = zajicRow(i);
    }
    return r;
  }

  /// A hare on [p] is past every hound: the hounds cannot come back for it.
  static bool escaped(String board, int p) => zajicRow(p) > lastHoundRow(board);

  @override
  ZajicAction aiAction(ZajicState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return zajicAi(s, seat, level, ai);
  }

  @override
  List<GameEvent> events(ZajicState prev, ZajicAction a, ZajicState next) {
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
    if (next.over) return out..add(_endEvent(next));
    final d = zajicHarePath(next.board).distance;
    if (a.by == Seat.b && d > 0 && d <= 2) out.add(const GameEvent(GameEventType.nearWin, seat: Seat.b));
    if (a.by == Seat.a && moves(next.board, Seat.b).length == 1) {
      out.add(const GameEvent(GameEventType.nearWin, seat: Seat.a));
    }
    return out..add(GameEvent(GameEventType.turnPassed, seat: next.turn));
  }

  GameEvent _endEvent(ZajicState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(ZajicState s, ZajicAction action) {
    if (action.by == null) return HintReason.generic;
    final next = play(s.board, action.from, action.to);
    if (action.by == Seat.a) {
      if (moves(next, Seat.b).length < moves(s.board, Seat.b).length) return HintReason.block;
      return zajicHarePath(next).distance < 0 ? HintReason.safe : HintReason.generic;
    }
    return zajicHarePath(next).distance >= 0 ? HintReason.threat : HintReason.generic;
  }

  @override
  ZajicResult? result(ZajicState s) => s.over ? ZajicResult(s.winner, s.plies, s.config.fastPlies) : null;

  @override
  Map<String, Object?> view(ZajicState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  ZajicAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const ZajicAction.timeout();
    return ZajicAction(Seat.fromId(json['by'] as String), json['from'] as int, json['to'] as int);
  }

  @override
  Map<String, Object?> actionToJson(ZajicAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(ZajicState s) => {
    'board': s.board,
    'turn': s.turn.id,
    'plies': s.plies,
    'stall': s.stall,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
