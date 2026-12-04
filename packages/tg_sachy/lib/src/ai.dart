/// The chess AI of specs/games/sachy.md: alpha-beta with a node budget and a capture-only quiescence search.
library;

import 'board.dart';

const mateScore = 100000;
const _value = [0, 100, 300, 310, 500, 900, 0];

/// Static evaluation from seat A's side (spec "AI").
int evaluate(Pos p) {
  var v = 0;
  final w = p.w, h = p.h;
  for (var s = 0; s < p.sq.length; s++) {
    final piece = p.sq[s];
    if (piece == 0) continue;
    final side = piece > 0 ? 1 : -1;
    final kind = piece.abs();
    final r = s ~/ w, c = s % w;
    final fileDist = (2 * c - (w - 1)).abs();
    final cent = (w - 1 + h - 1) - fileDist - (2 * r - (h - 1)).abs();
    var x = _value[kind];
    switch (kind) {
      case pawn:
        final advanced = side == 1 ? (h - 2) - r : r - 1;
        x += 8 * advanced + (w - 1 - fileDist);
      case knight:
        x += 3 * cent;
      case bishop:
        x += 2 * cent;
      case queen:
        x += cent;
      case king:
        x -= 2 * cent;
    }
    v += side * x;
  }
  return v;
}

/// MVV-LVA order key: the most valuable victim first, then the cheapest attacker (smaller = earlier).
int _orderKey(Pos p, int m) {
  final cs = p.capturedSquare(m);
  if (cs < 0) return 0;
  return -(_value[p.sq[cs].abs()] * 10 - _value[p.sq[mvFrom(m)].abs()] ~/ 10) - 1;
}

/// Stable sort: captures by MVV-LVA, the rest keeps its order.
List<int> ordered(Pos p, List<int> ms) {
  final keyed = [for (var i = 0; i < ms.length; i++) (_orderKey(p, ms[i]), i, ms[i])];
  keyed.sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2));
  return [for (final k in keyed) k.$3];
}

/// Iterative deepening over [legal] (already in `legalActions` order) up to [maxDepth] plies within [budget] nodes.
/// Returns the best move of the last depth searched completely, or the first legal move.
int searchBest(Pos root, List<int> legal, int maxDepth, int budget) {
  final search = _Search(budget);
  var order = ordered(root, legal);
  var best = legal.first;
  for (var depth = 1; depth <= maxDepth; depth++) {
    int? bestAt;
    var alpha = -mateScore * 2;
    for (final m in order) {
      final v = -search.negamax(root.play(m), depth - 1, -mateScore * 2, -alpha, 1);
      if (search.exhausted) break;
      if (bestAt == null || v > alpha) {
        alpha = v;
        bestAt = m;
      }
    }
    if (search.exhausted || bestAt == null) break;
    best = bestAt;
    order = [best, ...order.where((m) => m != best)];
  }
  return best;
}

class _Search {
  _Search(this.budget);

  final int budget;
  int nodes = 0;
  bool get exhausted => nodes >= budget;

  /// Value for the side to move of [p].
  int negamax(Pos p, int depth, int alpha, int beta, int ply) {
    nodes++;
    final ms = p.legal();
    if (ms.isEmpty) return p.inCheck ? -mateScore + ply : 0;
    if (depth <= 0) return quiesce(p, alpha, beta);
    if (exhausted) return p.side * evaluate(p);
    var v = -mateScore * 2;
    for (final m in ordered(p, ms)) {
      final c = -negamax(p.play(m), depth - 1, -beta, -alpha, ply + 1);
      if (c > v) v = c;
      if (v > alpha) alpha = v;
      if (alpha >= beta || exhausted) break;
    }
    return v;
  }

  int quiesce(Pos p, int alpha, int beta) {
    nodes++;
    final stand = p.side * evaluate(p);
    if (stand >= beta || exhausted) return stand;
    if (stand > alpha) alpha = stand;
    var v = stand;
    for (final m in ordered(p, p.legal(capturesOnly: true))) {
      final c = -quiesce(p.play(m), -beta, -alpha);
      if (c > v) v = c;
      if (v > alpha) alpha = v;
      if (alpha >= beta || exhausted) break;
    }
    return v;
  }
}
