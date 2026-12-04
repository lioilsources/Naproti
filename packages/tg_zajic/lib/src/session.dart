import 'package:table_api/table_api.dart';

import 'rules.dart';

/// One game of Zajíc a psi at the table, without UI: history for undo, AI streams per seat, hints.
/// Seats here are rules seats.
class ZajicSession {
  ZajicSession({required this.config, required this.seed}) {
    state = rules.init(config.toJson(), seed);
    ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  }

  final ZajicConfig config;
  final int seed;
  final rules = ZajicRules();
  late ZajicState state;
  late final Map<Seat, Prng> ai;
  final List<ZajicState> history = [];

  ZajicAction? lastMove;

  Seat? get toMove => rules.toMove(state);
  ZajicResult? get result => rules.result(state);
  List<ZajicAction> get legal => toMove == null ? const [] : rules.legalActions(state, toMove!);

  List<GameEvent> play(ZajicAction a) {
    final prev = state;
    state = rules.apply(prev, a);
    history.add(prev);
    lastMove = a;
    return rules.events(prev, a, state);
  }

  /// The AI move of [seat] at [level] with that seat's stream.
  ZajicAction aiMove(Seat seat, int level) => rules.aiAction(state, seat, level, ai[seat]!);

  /// A hint for the seat to move: the best move and why (NAPROTI_PLAN 8.2). A fresh stream, so asking for a hint
  /// never changes what the guide will play.
  ({ZajicAction action, HintReason reason}) hint(int level) {
    final seat = toMove!;
    final a = rules.aiAction(state, seat, level, seatAiPrng(seed ^ state.plies, seat));
    return (action: a, reason: rules.explain(state, a));
  }

  bool get canUndo => history.isNotEmpty && result == null;

  /// Takes back moves until it is [seat]'s turn again (one ply in naproti, two in solo).
  void undoFor(Seat seat) {
    while (history.isNotEmpty) {
      state = history.removeLast();
      if (state.turn == seat) break;
    }
    lastMove = null;
  }

  void timeout() => play(const ZajicAction.timeout());
}
