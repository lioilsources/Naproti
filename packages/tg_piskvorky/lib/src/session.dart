import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// One game of Piškvorky at the table, without UI: history for undo, the picked cell waiting for its
/// confirming tap, AI streams per seat. Seats here are rules seats; the widget maps them to physical edges.
class PiskvorkySession {
  PiskvorkySession({required this.config, required this.seed, this.line = gttLine}) : rules = PiskvorkyTable() {
    state = rules.start(config, seed, line: line);
    ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  }

  final PiskvorkyConfig config;
  final int seed;

  /// Marks in a row that win (5, junior fewer).
  final int line;
  final PiskvorkyTable rules;
  late PiskvorkyV2State state;
  late final Map<Seat, Prng> ai;
  final List<PiskvorkyV2State> history = [];

  /// The cell picked by the first tap (−1 = none); a second tap on it places the stone.
  int picked = -1;
  int lastMove = -1;

  /// Asked before a tapped stone is placed (the guide's tutorial, 8.1); false drops the move.
  bool Function(PiskvorkyV2Action action)? accept;

  /// Starts over from [s] (a tutorial step): no history, nothing picked.
  void resetTo(PiskvorkyV2State s) {
    state = s;
    history.clear();
    picked = -1;
    lastMove = -1;
  }

  int get size => config.size;
  Seat? get toMove => rules.toMove(state);
  PiskvorkyV2Result? get result => rules.result(state);

  /// The winning line once the game is won, else [].
  List<int> get winLine =>
      state.winner == null || lastMove < 0 ? const [] : lineThrough(state.inner.board, size, lastMove, line);

  bool isEmpty(int cell) => cell >= 0 && cell < state.board.length && state.board[cell] == '.';

  /// A tap on [cell] by the seat to move. With [confirm] the first tap only picks the cell and the second
  /// places the stone (small cells, GTT UI); returns the events when a stone was placed.
  List<GameEvent>? tap(int cell, {required bool confirm}) {
    final seat = toMove;
    if (seat == null || !isEmpty(cell)) {
      picked = -1;
      return null;
    }
    if (confirm && picked != cell) {
      picked = cell;
      return null;
    }
    final a = PiskvorkyV2Action(seat, cell);
    if (accept != null && !accept!(a)) {
      picked = -1;
      return null;
    }
    return play(a);
  }

  List<GameEvent> play(PiskvorkyV2Action a) {
    final prev = state;
    final next = rules.apply(prev, a);
    final ev = rules.events(prev, a, next);
    history.add(prev);
    state = next;
    picked = -1;
    if (a.by != null) lastMove = a.cell;
    return ev;
  }

  /// The AI move of [seat] at [level] with that seat's stream.
  PiskvorkyV2Action aiMove(Seat seat, int level) => rules.aiAction(state, seat, level, ai[seat]!);

  /// A hint for the seat to move: the best cell and why (NAPROTI_PLAN 8.2). Uses a fresh stream,
  /// so asking for a hint never changes what the guide will play.
  ({PiskvorkyV2Action action, HintReason reason}) hint(int level) {
    final seat = toMove!;
    final a = rules.aiAction(state, seat, level, seatAiPrng(seed ^ history.length, seat));
    return (action: a, reason: rules.explain(state, a));
  }

  bool get canUndo => history.isNotEmpty && !state.over;

  /// Takes back moves until it is [seat]'s turn again (one stone in naproti, two in solo).
  void undoFor(Seat seat) {
    while (history.isNotEmpty) {
      state = history.removeLast();
      if (state.turn == seat) break;
    }
    picked = -1;
    lastMove = -1;
  }

  List<GameEvent> timeout() => play(const PiskvorkyV2Action.timeout());
}
