import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/ctyri.md, version 2: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Pure Dart: no Flutter here.

/// Board characters in v2: `a` disc of seat A, `b` of seat B, `.` empty.
String boardToV2(String gtt) => gtt.replaceAll('x', 'a').replaceAll('o', 'b');
String boardToGtt(String v2) => v2.replaceAll('a', 'x').replaceAll('b', 'o');

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;
String _gttChar(Seat s) => s == Seat.a ? 'x' : 'o';

class CtyriV2State {
  const CtyriV2State(this.inner);

  final CtyriState inner;

  String get board => boardToV2(inner.board);
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;

  /// Discs on the board.
  int get discs => 42 - '.'.allMatches(inner.board).length;

  /// Null while running or after a draw.
  Seat? get winner => inner.winner == 'player' || inner.winner == 'ai' ? _seatOf(inner.winner) : null;

  Map<String, Object?> toJson() => {
    'board': board,
    'turn': turn.id,
    'moves': inner.moves,
    'over': inner.over,
    'winner': switch (inner.winner) {
      'player' => 'a',
      'ai' => 'b',
      final w => w,
    },
    'rng': inner.rng,
  };
}

/// `{by: a|b, col}` or `{by: timeout}`.
class CtyriV2Action {
  const CtyriV2Action(Seat this.by, this.col);
  const CtyriV2Action.timeout() : by = null, col = -1;

  /// Null for timeout.
  final Seat? by;
  final int col;

  CtyriAction get inner => by == null ? const CtyriAction.timeout() : CtyriAction(_sideOf(by!), col);

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'col': col};

  @override
  bool operator ==(Object other) => other is CtyriV2Action && other.by == by && other.col == col;

  @override
  int get hashCode => Object.hash(by, col);

  @override
  String toString() => toJson().toString();
}

class CtyriV2Result extends TableResult {
  CtyriV2Result(this.inner, this.discs);

  final CtyriResult inner;
  final int discs;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// The winner gets 20 per empty hole (v1 formula for both seats), the loser 0.
  @override
  int get scoreA => winner == Seat.a ? (42 - discs) * 20 : 0;
  @override
  int get scoreB => winner == Seat.b ? (42 - discs) * 20 : 0;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'moves': inner.moves};
}

/// The hole a disc dropped into [col] lands on in a GTT board, or -1 when the column is full.
int landingIn(String gttBoard, int col) {
  for (var r = rows - 1; r >= 0; r--) {
    if (gttBoard[r * cols + col] == '.') return r * cols + col;
  }
  return -1;
}

/// Holes where [seat] would complete four right now (one per playable column).
List<int> winningDrops(String gttBoard, Seat seat) => [
  for (var c = 0; c < cols; c++)
    if (_winsAt(gttBoard, landingIn(gttBoard, c), seat)) landingIn(gttBoard, c),
];

bool _winsAt(String gttBoard, int cell, Seat seat) =>
    cell >= 0 && winningLine(gttBoard.replaceRange(cell, cell + 1, _gttChar(seat)), cell).isNotEmpty;

class CtyriTable extends TableRules<CtyriV2State, CtyriV2Action, CtyriV2Result> {
  final CtyriRules gtt = CtyriRules();

  @override
  String get id => 'ctyri';

  @override
  int get specVersion => 2;

  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  CtyriV2State init(Map<String, Object?> config, int seed) => CtyriV2State(gtt.init(config, seed));

  CtyriV2State start(CtyriConfig config, int seed) => CtyriV2State(gtt.start(config, seed));

  @override
  Seat? toMove(CtyriV2State s) => s.over ? null : s.turn;

  @override
  List<CtyriV2Action> legalActions(CtyriV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [for (final a in gtt.legalActions(s.inner)) CtyriV2Action(seat, a.col)];
  }

  /// The hole a disc dropped into [col] lands on, or -1 (UI).
  int landing(CtyriV2State s, int col) => landingIn(s.inner.board, col);

  @override
  CtyriV2State apply(CtyriV2State s, CtyriV2Action action) {
    try {
      return CtyriV2State(gtt.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's search is side-symmetric, so it decides for either seat (B in solo, A for hints).
  @override
  CtyriV2Action aiAction(CtyriV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return CtyriV2Action(seat, gtt.aiAction(s.inner, level, ai).col);
  }

  @override
  CtyriV2Result? result(CtyriV2State s) {
    final r = gtt.result(s.inner);
    return r == null ? null : CtyriV2Result(r, s.discs);
  }

  /// The winning four (or more) through the last disc, in board order; empty without a winner.
  List<int> winLine(CtyriV2State prev, CtyriV2State next) {
    if (next.winner == null) return const [];
    for (var i = 0; i < 42; i++) {
      if (prev.inner.board[i] != next.inner.board[i]) return winningLine(next.inner.board, i);
    }
    return const [];
  }

  @override
  List<GameEvent> events(CtyriV2State prev, CtyriV2Action action, CtyriV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null) {
      final before = prev.inner.board, after = next.inner.board;
      final cell = landingIn(before, action.col);
      out.add(GameEvent(GameEventType.moved, seat: seat, pieces: [action.col], cells: [cell]));
      if (_winsAt(before, cell, seat.other)) {
        out.add(GameEvent(GameEventType.blocked, seat: seat, cells: [cell]));
      }
      if (!next.over) {
        final old = winningDrops(before, seat).toSet();
        final now = winningDrops(after, seat);
        if (now.any((c) => !old.contains(c))) out.add(GameEvent(GameEventType.threatened, seat: seat, cells: now));
      }
    }
    if (next.over) {
      final w = next.winner;
      out.add(
        w == null
            ? const GameEvent(GameEventType.draw)
            : GameEvent(GameEventType.won, seat: w, cells: winLine(prev, next)),
      );
    } else {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Nothing is hidden: every seat sees the whole state.
  @override
  Map<String, Object?> view(CtyriV2State s, Seat? seat) => s.toJson();

  /// score: the drop wins; block: it takes the other seat's winning hole; risk: the other seat can win
  /// right after it; threat: it opens a winning hole of its own; otherwise safe.
  @override
  HintReason explain(CtyriV2State s, CtyriV2Action action) {
    final seat = s.turn;
    final before = s.inner.board;
    final cell = landingIn(before, action.col);
    if (_winsAt(before, cell, seat)) return HintReason.score;
    if (_winsAt(before, cell, seat.other)) return HintReason.block;
    final after = apply(s, action).inner.board;
    if (winningDrops(after, seat.other).isNotEmpty) return HintReason.risk;
    if (winningDrops(after, seat).isNotEmpty) return HintReason.threat;
    return HintReason.safe;
  }

  @override
  CtyriV2Action actionFromJson(Map<String, Object?> j) => j['by'] == 'timeout'
      ? const CtyriV2Action.timeout()
      : CtyriV2Action(Seat.fromId(j['by'] as String), j['col'] as int);

  @override
  Map<String, Object?> actionToJson(CtyriV2Action a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(CtyriV2State s) => s.toJson();
}
