import 'package:table_api/table_api.dart';

/// Rychlík data: config, state, actions and result (specs/games/rychlik.md v1). Pure Dart: no Flutter.

class RychlikConfig {
  const RychlikConfig({
    this.ranks = 10,
    this.colors = 4,
    this.hand = 15,
    this.row = 4,
    this.wrap = true,
    this.maxStalls = 20,
    this.nearWin = 3,
    this.streak = 4,
    this.aiMissPct = const [30, 20, 12, 6, 2],
    this.aiSmartFrom = 3,
    this.starMargin = 6,
  });

  factory RychlikConfig.fromJson(Map<String, Object?> j) => RychlikConfig(
    ranks: j['ranks'] as int? ?? 10,
    colors: j['colors'] as int? ?? 4,
    hand: j['hand'] as int? ?? 15,
    row: j['row'] as int? ?? 4,
    wrap: j['wrap'] as bool? ?? true,
    maxStalls: j['maxStalls'] as int? ?? 20,
    nearWin: j['nearWin'] as int? ?? 3,
    streak: j['streak'] as int? ?? 4,
    aiMissPct: (j['aiMissPct'] as List?)?.cast<int>() ?? const [30, 20, 12, 6, 2],
    aiSmartFrom: j['aiSmartFrom'] as int? ?? 3,
    starMargin: j['starMargin'] as int? ?? 6,
  );

  final int ranks, colors, hand, row, maxStalls, nearWin, streak, aiSmartFrom, starMargin;
  final bool wrap;
  final List<int> aiMissPct;

  int rankOf(int card) => card % ranks + 1;
  int colorOf(int card) => card ~/ ranks;

  /// True when [card] may go on [top] (values differ by 1, with [wrap] also 1 and [ranks]).
  bool fits(int card, int top) {
    final d = (rankOf(card) - rankOf(top)).abs();
    return d == 1 || (wrap && ranks > 2 && d == ranks - 1);
  }
}

class RychlikState {
  const RychlikState({
    required this.config,
    required this.rows,
    required this.stocks,
    required this.piles,
    required this.side,
    required this.plays,
    required this.run,
    required this.runSeat,
    required this.stalls,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final RychlikConfig config;

  /// Open rows per seat (index 0 = a): card ids, -1 = empty place.
  final List<List<int>> rows;

  /// Draw piles per seat, face down, top = index 0.
  final List<List<int>> stocks;

  /// Centre piles bottom → top; pile 0 is left from seat A.
  final List<List<int>> piles;

  /// Side piles next to each centre pile, face down, top = last.
  final List<List<int>> side;
  final List<int> plays;
  final int run, stalls;
  final Seat? runSeat;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  List<int> rowOf(Seat s) => rows[s.index];
  List<int> stockOf(Seat s) => stocks[s.index];
  int top(int pile) => piles[pile].last;

  /// Cards a seat still has to get rid of (row + draw pile).
  int left(Seat s) => rowOf(s).where((c) => c >= 0).length + stockOf(s).length;
}

enum RychlikOp { play, wait, flip, timeout }

/// `{by, op: play, slot, pile}`, `{by, op: wait}`, `{by: clock, op: flip}` or `{by: timeout}`.
class RychlikAction {
  const RychlikAction.play(Seat this.by, this.slot, this.pile) : op = RychlikOp.play;
  const RychlikAction.wait(Seat this.by) : op = RychlikOp.wait, slot = -1, pile = -1;
  const RychlikAction.flip() : by = null, op = RychlikOp.flip, slot = -1, pile = -1;
  const RychlikAction.timeout() : by = null, op = RychlikOp.timeout, slot = -1, pile = -1;

  final Seat? by;
  final RychlikOp op;
  final int slot, pile;

  Map<String, Object?> toJson() => switch (op) {
    RychlikOp.play => {'by': by!.id, 'op': 'play', 'slot': slot, 'pile': pile},
    RychlikOp.wait => {'by': by!.id, 'op': 'wait'},
    RychlikOp.flip => {'by': 'clock', 'op': 'flip'},
    RychlikOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is RychlikAction && other.by == by && other.op == op && other.slot == slot && other.pile == pile;

  @override
  int get hashCode => Object.hash(by, op, slot, pile);

  @override
  String toString() => toJson().toString();
}

class RychlikResult extends TableResult {
  RychlikResult(this.winner, this.scoreA, this.scoreB, this.leftA, this.leftB, this.starMargin);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int leftA, leftB, starMargin;

  @override
  int get stars => switch (winner) {
    Seat.a => leftB >= starMargin ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'left': {'a': leftA, 'b': leftB},
  };
}
