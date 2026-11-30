import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// One game of Dáma at the table, without UI: history for undo, the selection of a multi-step path,
/// AI streams per seat. Seats here are rules seats; the widget maps them to physical edges.
class DamaSession {
  DamaSession({required this.config, required this.seed}) : rules = DamaTable() {
    state = rules.start(config, seed);
    ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  }

  final DamaConfig config;
  final int seed;
  final DamaTable rules;
  late DamaV2State state;
  late final Map<Seat, Prng> ai;
  final List<DamaV2State> history = [];
  final List<List<GameEvent>> eventLog = [];

  /// Squares of the path picked so far by the seat to move.
  List<int> partial = const [];
  List<int> lastMove = const [];

  Seat? get toMove => rules.toMove(state);
  DamaV2Result? get result => rules.result(state);

  List<DamaV2Action> get legal => toMove == null ? const [] : rules.legalActions(state, toMove!);

  /// Legal paths that continue the current partial path.
  List<DamaV2Action> get candidates => [
    for (final a in legal)
      if (a.path.length > partial.length && _startsWith(a.path, partial)) a,
  ];

  /// Squares the next tap may go to (pieces to pick, or the next landing square).
  Set<int> get targets =>
      partial.isEmpty ? {for (final a in legal) a.path.first} : {for (final a in candidates) a.path[partial.length]};

  static bool _startsWith(List<int> path, List<int> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (path[i] != prefix[i]) return false;
    }
    return true;
  }

  /// A tap on [square] by the seat to move. Returns the events when it completed a move.
  List<GameEvent>? tap(int square) {
    final movable = {for (final a in legal) a.path.first};
    if (partial.isEmpty || (movable.contains(square) && !targets.contains(square))) {
      partial = movable.contains(square) ? [square] : const [];
      return _autoComplete();
    }
    if (!targets.contains(square)) {
      partial = const [];
      return null;
    }
    partial = [...partial, square];
    return _autoComplete();
  }

  /// Plays the move when the partial path names exactly one legal action, or equals one.
  List<GameEvent>? _autoComplete() {
    if (partial.isEmpty) return null;
    final c = [
      for (final a in legal)
        if (_startsWith(a.path, partial)) a,
    ];
    if (c.length == 1 && partial.length > 1) return play(c.single);
    for (final a in c) {
      if (a.path.length == partial.length) return play(a);
    }
    return null;
  }

  List<GameEvent> play(DamaV2Action a) {
    final prev = state;
    final next = rules.apply(prev, a);
    final ev = rules.events(prev, a, next);
    history.add(prev);
    eventLog.add(ev);
    state = next;
    partial = const [];
    lastMove = a.path;
    return ev;
  }

  /// The AI move of [seat] at [level] with that seat's stream.
  DamaV2Action aiMove(Seat seat, int level) => rules.aiAction(state, seat, level, ai[seat]!);

  /// A hint for the seat to move: the best move and why (NAPROTI_PLAN 8.2). Uses a fresh stream,
  /// so asking for a hint never changes what the guide will play.
  ({DamaV2Action action, HintReason reason}) hint(int level) {
    final seat = toMove!;
    final a = rules.aiAction(state, seat, level, seatAiPrng(seed ^ state.plies, seat));
    return (action: a, reason: rules.explain(state, a));
  }

  bool get canUndo => history.isNotEmpty;

  /// The seat that made the last move, or null.
  Seat? get lastMover => history.isEmpty ? null : history.last.turn;

  /// Takes back moves until it is [seat]'s turn again (one ply in naproti, two in solo).
  void undoFor(Seat seat) {
    while (history.isNotEmpty) {
      state = history.removeLast();
      eventLog.removeLast();
      if (state.turn == seat) break;
    }
    partial = const [];
    lastMove = const [];
  }

  void timeout() => play(const DamaV2Action.timeout());

  /// Giving up: the other seat wins (UI only; rules do not know resignations).
  Seat resign(Seat seat) => seat.other;
}
