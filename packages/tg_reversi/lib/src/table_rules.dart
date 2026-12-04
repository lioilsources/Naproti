import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/reversi.md, version 2: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` (`x`) is seat A, `ai` (`o`) is seat B. Pure Dart: no Flutter here.

/// Board characters in v2: `a` disc of seat A, `b` of seat B, `.` empty.
String boardToV2(String gtt) => gtt.replaceAll('x', 'a').replaceAll('o', 'b');
String boardToGtt(String v2) => v2.replaceAll('a', 'x').replaceAll('b', 'o');

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

/// Corner cells: a disc there can never be flipped.
const reversiCorners = [0, 7, 56, 63];

class ReversiV2State {
  const ReversiV2State(this.inner);

  final ReversiState inner;

  String get board => boardToV2(inner.board);
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get plies => inner.plies;

  /// Discs of [seat] on the board.
  int discsOf(Seat seat) => discs(inner.board, _sideOf(seat));

  /// Null while running or after a draw.
  Seat? get winner => inner.winner == 'player' || inner.winner == 'ai' ? _seatOf(inner.winner) : null;

  Map<String, Object?> toJson() => {
    'board': board,
    'turn': turn.id,
    'plies': inner.plies,
    'passes': inner.passes,
    'over': inner.over,
    'winner': switch (inner.winner) {
      'player' => 'a',
      'ai' => 'b',
      final w => w,
    },
    'byCount': inner.byCount,
    'rng': inner.rng,
  };
}

/// `{by: a|b, cell}` (cell −1 = pass) or `{by: timeout}`.
class ReversiV2Action {
  const ReversiV2Action(this.by, this.cell);
  const ReversiV2Action.timeout() : by = null, cell = -1;

  /// Null for timeout.
  final Seat? by;
  final int cell;

  bool get isPass => by != null && cell < 0;

  ReversiAction get inner => by == null ? const ReversiAction.timeout() : ReversiAction(_sideOf(by!), cell);

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'cell': cell};

  @override
  bool operator ==(Object other) => other is ReversiV2Action && other.by == by && other.cell == cell;

  @override
  int get hashCode => Object.hash(by, cell);

  @override
  String toString() => toJson().toString();
}

class ReversiV2Result extends TableResult {
  ReversiV2Result(this.inner);

  final ReversiResult inner;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// 10 per own disc on the board (v1 `score` for seat A).
  @override
  int get scoreA => 10 * inner.player;
  @override
  int get scoreB => 10 * inner.ai;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'byCount': inner.byCount,
    'discs': {'a': inner.player, 'b': inner.ai},
  };
}

class ReversiTable extends TableRules<ReversiV2State, ReversiV2Action, ReversiV2Result> {
  final ReversiRules gtt = ReversiRules();

  @override
  String get id => 'reversi';

  @override
  int get specVersion => 2;

  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  ReversiV2State init(Map<String, Object?> config, int seed) => ReversiV2State(gtt.init(config, seed));

  ReversiV2State start(ReversiConfig config, int seed) => ReversiV2State(gtt.start(config, seed));

  @override
  Seat? toMove(ReversiV2State s) => s.over ? null : s.turn;

  /// Cells ascending, or only the pass (cell −1) when the seat has no move.
  @override
  List<ReversiV2Action> legalActions(ReversiV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [for (final a in gtt.legalActions(s.inner)) ReversiV2Action(seat, a.cell)];
  }

  @override
  ReversiV2State apply(ReversiV2State s, ReversiV2Action action) {
    try {
      return ReversiV2State(gtt.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's search is side-symmetric, so it decides for either seat (B in solo, A for hints).
  @override
  ReversiV2Action aiAction(ReversiV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return ReversiV2Action(seat, gtt.aiAction(s.inner, level, ai).cell);
  }

  @override
  ReversiV2Result? result(ReversiV2State s) {
    final r = gtt.result(s.inner);
    return r == null ? null : ReversiV2Result(r);
  }

  /// Cells that changed from the other seat's disc to [seat]'s, ascending.
  static List<int> flipped(String before, String after, Seat seat) => [
    for (var i = 0; i < 64; i++)
      if (before[i] == seat.other.id && after[i] == seat.id) i,
  ];

  @override
  List<GameEvent> events(ReversiV2State prev, ReversiV2Action action, ReversiV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null && !action.isPass) {
      final cell = action.cell;
      out.add(GameEvent(GameEventType.moved, seat: seat, pieces: [cell], cells: [cell]));
      out.add(
        GameEvent(GameEventType.captured, seat: seat, pieces: [cell], cells: flipped(prev.board, next.board, seat)),
      );
    }
    if (next.over) {
      final w = next.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn, detail: action.isPass ? 'pass' : ''));
    }
    return out;
  }

  /// Reversi has no hidden information: every seat sees the whole state.
  @override
  Map<String, Object?> view(ReversiV2State s, Seat? seat) => s.toJson();

  /// Corner = safe (never flipped); the opponent must pass = block; opens a corner to the opponent = risk;
  /// three or more flips = capture; else generic.
  @override
  HintReason explain(ReversiV2State s, ReversiV2Action action) {
    if (action.by == null || action.isPass) return HintReason.generic;
    if (reversiCorners.contains(action.cell)) return HintReason.safe;
    final next = apply(s, action);
    if (next.over) return HintReason.generic;
    final replies = legalActions(next, next.turn);
    if (replies.length == 1 && replies.single.isPass) return HintReason.block;
    final before = _cornerReplies(s, s.turn.other);
    for (final r in replies) {
      if (reversiCorners.contains(r.cell) && !before.contains(r.cell)) return HintReason.risk;
    }
    if (flipped(s.board, next.board, action.by!).length >= 3) return HintReason.capture;
    return HintReason.generic;
  }

  /// Corners [seat] could take if it were its turn on [s]'s board.
  Set<int> _cornerReplies(ReversiV2State s, Seat seat) {
    final swapped = ReversiV2State(s.inner.copyWith(turn: _sideOf(seat)));
    return {
      for (final a in legalActions(swapped, seat))
        if (reversiCorners.contains(a.cell)) a.cell,
    };
  }

  @override
  ReversiV2Action actionFromJson(Map<String, Object?> j) => j['by'] == 'timeout'
      ? const ReversiV2Action.timeout()
      : ReversiV2Action(Seat.fromId(j['by'] as String), j['cell'] as int);

  @override
  Map<String, Object?> actionToJson(ReversiV2Action a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(ReversiV2State s) => s.toJson();
}
