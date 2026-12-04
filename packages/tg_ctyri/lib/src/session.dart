import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// One game of Čtyři v řadě at the table, without UI: history for undo, AI streams per seat, the last drop
/// and the winning line. Seats here are rules seats; the widget maps them to physical edges.
class CtyriSession {
  CtyriSession({required this.config, required this.seed}) : rules = CtyriTable() {
    state = rules.start(config, seed);
    ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  }

  final CtyriConfig config;
  final int seed;
  final CtyriTable rules;
  late CtyriV2State state;
  late final Map<Seat, Prng> ai;
  final List<CtyriV2State> history = [];
  final List<List<GameEvent>> eventLog = [];

  /// The hole the last disc landed on, or -1.
  int lastCell = -1;

  /// The winning four once the game is won.
  List<int> line = const [];

  /// Asked before a dropped disc is played (the guide's tutorial, 8.1); false drops the move.
  bool Function(CtyriV2Action action)? accept;

  /// Starts over from [s] (a tutorial step): no history, no last drop.
  void resetTo(CtyriV2State s) {
    state = s;
    history.clear();
    eventLog.clear();
    lastCell = -1;
    line = const [];
  }

  Seat? get toMove => rules.toMove(state);
  CtyriV2Result? get result => rules.result(state);

  /// Columns the seat to move may drop into.
  Set<int> get openCols => toMove == null ? const {} : {for (final a in rules.legalActions(state, toMove!)) a.col};

  /// A drop into [col] by the seat to move; null when the column is full or nobody moves.
  List<GameEvent>? drop(int col) {
    final seat = toMove;
    if (seat == null || !openCols.contains(col)) return null;
    final a = CtyriV2Action(seat, col);
    if (accept != null && !accept!(a)) return null;
    return play(a);
  }

  List<GameEvent> play(CtyriV2Action a) {
    final prev = state;
    final next = rules.apply(prev, a);
    final ev = rules.events(prev, a, next);
    history.add(prev);
    eventLog.add(ev);
    state = next;
    lastCell = a.by == null ? -1 : rules.landing(prev, a.col);
    line = rules.winLine(prev, next);
    return ev;
  }

  /// The AI drop of [seat] at [level] with that seat's stream.
  CtyriV2Action aiMove(Seat seat, int level) => rules.aiAction(state, seat, level, ai[seat]!);

  /// A hint for the seat to move: the best drop and why (NAPROTI_PLAN 8.2). Uses a fresh stream,
  /// so asking for a hint never changes what the guide will play.
  ({CtyriV2Action action, HintReason reason}) hint(int level) {
    final seat = toMove!;
    final a = rules.aiAction(state, seat, level, seatAiPrng(seed ^ state.discs, seat));
    return (action: a, reason: rules.explain(state, a));
  }

  bool get canUndo => history.isNotEmpty;

  /// Takes back drops until it is [seat]'s turn again (one in naproti, two in solo).
  void undoFor(Seat seat) {
    while (history.isNotEmpty) {
      state = history.removeLast();
      eventLog.removeLast();
      if (state.turn == seat) break;
    }
    lastCell = -1;
    line = const [];
  }

  List<GameEvent> timeout() => play(const CtyriV2Action.timeout());
}
