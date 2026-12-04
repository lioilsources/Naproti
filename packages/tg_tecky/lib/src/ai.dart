import 'grid.dart';

/// Board analysis and the exact endgame search of Tečky (specs/games/tecky.md "AI"). The board is a bit mask of
/// drawn edges (n ≤ 5 → at most 60 bits). Pure Dart.
class TeckyAnalysis {
  TeckyAnalysis(this.g) : full = (1 << g.edgeCount) - 1;

  final TeckyGrid g;
  final int full;

  static bool drawn(int mask, int e) => (mask >> e) & 1 == 1;

  int sides(int mask, int box) => g.sides(box, (e) => drawn(mask, e));

  /// Boxes that drawing [e] closes (0–2).
  int closes(int mask, int e) {
    var k = 0;
    for (final b in g.edgeBoxes[e]) {
      if (sides(mask, b) == 3) k++;
    }
    return k;
  }

  List<int> undrawn(int mask) => [
    for (var e = 0; e < g.edgeCount; e++)
      if (!drawn(mask, e)) e,
  ];

  /// Edges that close a box, ascending.
  List<int> captures(int mask) => [
    for (var e = 0; e < g.edgeCount; e++)
      if (!drawn(mask, e) && closes(mask, e) > 0) e,
  ];

  /// Undrawn, closes nothing and gives no box its third side.
  bool isSafe(int mask, int e) {
    if (drawn(mask, e)) return false;
    for (final b in g.edgeBoxes[e]) {
      if (sides(mask, b) >= 2) return false;
    }
    return true;
  }

  List<int> safeEdges(int mask) => [
    for (var e = 0; e < g.edgeCount; e++)
      if (isSafe(mask, e)) e,
  ];

  /// Boxes the player to move takes by greedily drawing fourth sides.
  int greedyTake(int mask) {
    var m = mask, taken = 0;
    while (true) {
      final caps = captures(m);
      if (caps.isEmpty) return taken;
      taken += closes(m, caps.first);
      m |= 1 << caps.first;
    }
  }

  /// What the opponent takes after the player to move draws [e] (non-closing).
  int giveaway(int mask, int e) => greedyTake(mask | (1 << e));

  /// The smallest giveaway over all undrawn edges; 0 when nothing is left.
  int minGiveaway(int mask) {
    int? best;
    for (final e in undrawn(mask)) {
      final v = giveaway(mask, e);
      if (best == null || v < best) best = v;
    }
    return best ?? 0;
  }

  /// The other box next to [e] than [box], or −1 at the border.
  int across(int e, int box) {
    for (final b in g.edgeBoxes[e]) {
      if (b != box) return b;
    }
    return -1;
  }

  /// The missing side of a box with three sides.
  int missing(int mask, int box) => g.boxEdges[box].firstWhere((e) => !drawn(mask, e));

  /// Double-dealing candidates: for a box A with three sides whose missing side e leads into a box B with two,
  /// B's other free side f (leaving A and B to the opponent).
  List<int> declines(int mask) {
    final out = <int>{};
    for (var a = 0; a < g.boxCount; a++) {
      if (sides(mask, a) != 3) continue;
      final e = missing(mask, a);
      final b = across(e, a);
      if (b < 0 || sides(mask, b) != 2) continue;
      for (final f in g.boxEdges[b]) {
        if (f != e && !drawn(mask, f)) out.add(f);
      }
    }
    return out.toList()..sort();
  }

  /// The heuristic double deal (spec "AI" 3): f, or −1 when the AI should take.
  int doubleDeal(int mask) {
    if (safeEdges(mask).isNotEmpty) return -1;
    final threes = [
      for (var b = 0; b < g.boxCount; b++)
        if (sides(mask, b) == 3) b,
    ];
    if (threes.length != 1) return -1;
    final a = threes.single;
    final e = missing(mask, a);
    final b = across(e, a);
    if (b < 0 || sides(mask, b) != 2) return -1;
    final f = g.boxEdges[b].firstWhere((x) => x != e && !drawn(mask, x));
    final c = across(f, b);
    if (c >= 0 && sides(mask, c) >= 2) return -1;
    final after = mask | (1 << e) | (1 << f);
    if (after == full) return -1;
    return minGiveaway(after) >= 3 ? f : -1;
  }

  /// The first capture that gives no box its third side (an isolated box or the end of a chain), or −1.
  /// Taking it at once never hurts.
  int freeCapture(int mask) {
    for (final e in captures(mask)) {
      if (g.edgeBoxes[e].every((b) => sides(mask, b) != 2)) return e;
    }
    return -1;
  }

  /// Moves the search tries: a free capture alone, else the first capture and the declines, else every
  /// undrawn edge.
  List<int> candidates(int mask) {
    final caps = captures(mask);
    if (caps.isEmpty) return undrawn(mask);
    final free = freeCapture(mask);
    if (free >= 0) return [free];
    return {caps.first, ...declines(mask)}.toList()..sort();
  }
}

/// Exact negamax over the net boxes still to win for the player to move, memo by mask, budget in new positions.
class TeckySearch {
  TeckySearch(this.an, this.budget);

  final TeckyAnalysis an;
  final int budget;
  final Map<int, int> _memo = {};
  int nodes = 0;
  bool aborted = false;

  int value(int mask) {
    if (mask == an.full) return 0;
    final hit = _memo[mask];
    if (hit != null) return hit;
    if (++nodes > budget) {
      aborted = true;
      return 0;
    }
    int? best;
    for (final m in an.candidates(mask)) {
      final v = move(mask, m);
      if (aborted) return 0;
      if (best == null || v > best) best = v;
    }
    return _memo[mask] = best!;
  }

  /// The value of drawing [e] for the player who draws it.
  int move(int mask, int e) {
    final k = an.closes(mask, e);
    final next = mask | (1 << e);
    return k > 0 ? k + value(next) : -value(next);
  }

  /// The best root move (first of equals in ascending order), or −1 when the budget ran out.
  int best(int mask) {
    int? bestV;
    var bestE = -1;
    for (final e in an.candidates(mask)) {
      final v = move(mask, e);
      if (aborted) return -1;
      if (bestV == null || v > bestV) {
        bestV = v;
        bestE = e;
      }
    }
    return bestE;
  }
}
