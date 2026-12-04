import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// One game of Mlýn at the table, without UI: history for undo, the taps that compose one action
/// (stone, target, stone to take), AI streams per seat. Seats here are rules seats.
class MlynSession {
  MlynSession({required this.config, required this.seed, int fewerA = 0, int fewerB = 0}) : rules = MlynTable() {
    state = rules.start(config, seed, fewerA: fewerA, fewerB: fewerB);
    ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  }

  final MlynConfig config;
  final int seed;
  final MlynTable rules;
  late MlynV2State state;
  late final Map<Seat, Prng> ai;
  final List<MlynV2State> history = [];
  final List<List<GameEvent>> eventLog = [];

  /// The stone picked to move (-1 = none).
  int from = -1;

  /// The target that closed a mill; the next tap picks the stone to take (-1 = not yet).
  int to = -1;
  MlynV2Action? lastMove;

  /// Asked before a tapped action is played (the guide's tutorial, 8.1); false drops the action.
  bool Function(MlynV2Action action)? accept;

  /// Starts over from [s] (a tutorial step): no history, nothing picked.
  void resetTo(MlynV2State s) {
    state = s;
    history.clear();
    eventLog.clear();
    from = -1;
    to = -1;
    lastMove = null;
  }

  Seat? get toMove => rules.toMove(state);
  MlynV2Result? get result => rules.result(state);

  List<MlynV2Action> get legal => toMove == null ? const [] : rules.legalActions(state, toMove!);

  bool get placing => legal.isNotEmpty && legal.first.places;

  /// True when the seat to move must now pick a stone of the other seat.
  bool get removing => to >= 0;

  /// Points the next tap may go to: stones to take, places, own stones or targets of the picked stone.
  Set<int> get targets {
    if (removing) {
      return {
        for (final a in legal)
          if (a.from == from && a.to == to && a.remove >= 0) a.remove,
      };
    }
    if (placing || from >= 0) {
      return {
        for (final a in legal)
          if (a.from == from) a.to,
      };
    }
    return {for (final a in legal) a.from};
  }

  /// Stones the seat to move may pick up (moving phase).
  Set<int> get movable => placing ? const {} : {for (final a in legal) a.from};

  /// The board as the player sees it while composing: the picked stone already stands on [to].
  String get shownBoard {
    if (!removing) return state.board;
    final b = state.board.split('');
    if (from >= 0) b[from] = '.';
    b[to] = state.turn.id;
    return b.join();
  }

  /// A tap on [point] by the seat to move. Returns the events when it completed an action.
  List<GameEvent>? tap(int point) {
    if (removing) {
      if (!targets.contains(point)) return null;
      return _commit(legal.firstWhere((a) => a.from == from && a.to == to && a.remove == point));
    }
    if (!placing && movable.contains(point)) {
      from = point == from ? -1 : point;
      return null;
    }
    if (!placing && from < 0) return null;
    final c = [
      for (final a in legal)
        if (a.from == (placing ? -1 : from) && a.to == point) a,
    ];
    if (c.isEmpty) {
      from = -1;
      return null;
    }
    if (c.length == 1) return _commit(c.single);
    to = point;
    return null;
  }

  List<GameEvent>? _commit(MlynV2Action a) {
    if (accept != null && !accept!(a)) {
      from = -1;
      to = -1;
      return null;
    }
    return play(a);
  }

  /// Drops a half-composed action (not after a mill: the stone must be taken).
  void cancel() {
    if (!removing) from = -1;
  }

  List<GameEvent> play(MlynV2Action a) {
    final prev = state;
    final next = rules.apply(prev, a);
    final ev = rules.events(prev, a, next);
    history.add(prev);
    eventLog.add(ev);
    state = next;
    from = -1;
    to = -1;
    lastMove = a;
    return ev;
  }

  /// The AI move of [seat] at [level] with that seat's stream.
  MlynV2Action aiMove(Seat seat, int level) => rules.aiAction(state, seat, level, ai[seat]!);

  /// A hint for the seat to move: the best move and why (NAPROTI_PLAN 8.2). Uses a fresh stream,
  /// so asking for a hint never changes what the guide will play.
  ({MlynV2Action action, HintReason reason}) hint(int level) {
    final seat = toMove!;
    final a = rules.aiAction(state, seat, level, seatAiPrng(seed ^ state.plies, seat));
    return (action: a, reason: rules.explain(state, a));
  }

  bool get canUndo => history.isNotEmpty;

  /// Takes back moves until it is [seat]'s turn again (one ply in naproti, two in solo).
  void undoFor(Seat seat) {
    while (history.isNotEmpty) {
      state = history.removeLast();
      eventLog.removeLast();
      if (state.turn == seat) break;
    }
    from = -1;
    to = -1;
    lastMove = null;
  }

  List<GameEvent> timeout() => play(const MlynV2Action.timeout());
}
