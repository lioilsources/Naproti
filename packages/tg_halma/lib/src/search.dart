import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Moves, goals and the AI search of Halma on a code board (0 empty, 1 seat A, 2 seat B). Pure Dart.
class HalmaMoves {
  HalmaMoves(this.g);

  final HalmaGeo g;

  static int code(Seat seat) => seat == Seat.a ? 1 : 2;

  bool isStep(int from, int to) =>
      (g.row(from) - g.row(to)).abs() <= 1 && (g.col(from) - g.col(to)).abs() <= 1 && from != to;

  /// Squares reachable by a chain of jumps from [from] (the piece has left [from]), with the square each
  /// was first reached from; breadth-first in the spec's direction order.
  Map<int, int> _jumps(List<int> cells, int from) {
    final prev = <int, int>{from: -1};
    final queue = [from];
    for (var k = 0; k < queue.length; k++) {
      final p = queue[k];
      for (final (dr, dc) in halmaDirs) {
        final over = g.at(g.row(p) + dr, g.col(p) + dc);
        if (over < 0 || over == from || cells[over] == 0) continue;
        final land = g.at(g.row(p) + 2 * dr, g.col(p) + 2 * dc);
        if (land < 0 || (cells[land] != 0 && land != from) || prev.containsKey(land)) continue;
        prev[land] = p;
        queue.add(land);
      }
    }
    return prev;
  }

  /// Targets of the piece on [from], ascending.
  List<int> targets(List<int> cells, int from) {
    final seat = cells[from] == 1 ? Seat.a : Seat.b;
    final out = <int>{};
    for (final (dr, dc) in halmaDirs) {
      final t = g.at(g.row(from) + dr, g.col(from) + dc);
      if (t >= 0 && cells[t] == 0) out.add(t);
    }
    out.addAll(_jumps(cells, from).keys);
    out.remove(from);
    if (g.inGoal(seat, from)) out.removeWhere((t) => !g.inGoal(seat, t));
    return out.toList()..sort();
  }

  /// Every move of [seat], ordered by from then to.
  List<(int, int)> all(List<int> cells, Seat seat) {
    final c = code(seat);
    return [
      for (var i = 0; i < cells.length; i++)
        if (cells[i] == c)
          for (final t in targets(cells, i)) (i, t),
    ];
  }

  /// A step `[from, to]` or the shortest jump chain.
  List<int> path(List<int> cells, int from, int to) {
    if (isStep(from, to) && cells[to] == 0) return [from, to];
    final prev = _jumps(cells, from);
    if (!prev.containsKey(to)) return [from, to];
    final out = [to];
    for (var p = prev[to]!; p >= 0; p = prev[p]!) {
      out.add(p);
    }
    return out.reversed.toList();
  }

  /// Squares of [seat]'s goal still to fill: empty, or held by the other seat while [squat] is off.
  int missing(List<int> cells, Seat seat, {required bool squat}) => [
    for (final i in g.goal(seat))
      if (cells[i] == 0 || (!squat && cells[i] != code(seat))) i,
  ].length;

  /// Every goal square taken by [seat]; with [squat] the other seat's pieces count too, but at least one square
  /// must be [seat]'s own (spec "Konec").
  bool filled(List<int> cells, Seat seat, {required bool squat}) {
    var own = false;
    for (final i in g.goal(seat)) {
      if (cells[i] == 0 || (!squat && cells[i] != code(seat))) return false;
      if (cells[i] == code(seat)) own = true;
    }
    return own;
  }

  /// The winner after [mover] moved: the mover first, then the other seat.
  Seat? winner(List<int> cells, Seat mover, {required bool squat}) =>
      filled(cells, mover, squat: squat) ? mover : (filled(cells, mover.other, squat: squat) ? mover.other : null);

  /// `10 × Σ d + 3 × max d` over [seat]'s pieces (spec "AI").
  int cost(List<int> cells, Seat seat) {
    final c = code(seat);
    var sum = 0, max = 0;
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] != c) continue;
      final d = g.dist(seat, i);
      sum += d;
      if (d > max) max = d;
    }
    return 10 * sum + 3 * max;
  }
}

/// Alpha-beta with iterative deepening and a node budget; values from seat A's side.
class HalmaSearch {
  HalmaSearch(this.m, this.budget, this.squatPlies);

  final HalmaMoves m;
  final int budget, squatPlies;
  int nodes = 0;
  bool get exhausted => nodes >= budget;

  static const _win = 100000;

  /// The best of [legal] for [seat] (spec "AI"): the last depth searched completely counts.
  (int, int) best(List<int> cells, Seat seat, int plies, List<(int, int)> legal, int maxDepth) {
    var order = legal;
    var best = legal.first;
    for (var depth = 1; depth <= maxDepth; depth++) {
      (int, int)? bestAt;
      int? bestV;
      for (final mv in order) {
        final v = _child(cells, mv, seat, depth - 1, plies + 1, -_win * 2, _win * 2);
        if (exhausted) break;
        if (bestV == null || (seat == Seat.a ? v > bestV : v < bestV)) {
          bestV = v;
          bestAt = mv;
        }
      }
      if (exhausted || bestAt == null) break;
      best = bestAt;
      order = [best, ...legal.where((a) => a != best)];
    }
    return best;
  }

  int _child(List<int> cells, (int, int) mv, Seat mover, int depth, int plies, int alpha, int beta) {
    final (f, t) = mv;
    final c = cells[f];
    cells[t] = c;
    cells[f] = 0;
    final w = m.winner(cells, mover, squat: plies >= squatPlies);
    final v = w != null
        ? (w == Seat.a ? _win - plies : -_win + plies)
        : _value(cells, mover.other, depth, plies, alpha, beta);
    cells[f] = c;
    cells[t] = 0;
    return v;
  }

  int _value(List<int> cells, Seat toMove, int depth, int plies, int alpha, int beta) {
    nodes++;
    if (depth <= 0 || exhausted) return m.cost(cells, Seat.b) - m.cost(cells, Seat.a);
    final ms = m.all(cells, toMove);
    if (ms.isEmpty) return m.cost(cells, Seat.b) - m.cost(cells, Seat.a);
    // Larger distance gain first; a stable sort keeps the legalActions order on ties.
    int gain((int, int) mv) => m.g.dist(toMove, mv.$1) - m.g.dist(toMove, mv.$2);
    final ordered = [...ms];
    _stableSortDesc(ordered, gain);
    var v = toMove == Seat.a ? -_win * 2 : _win * 2;
    for (final mv in ordered) {
      final c = _child(cells, mv, toMove, depth - 1, plies + 1, alpha, beta);
      if (toMove == Seat.a) {
        if (c > v) v = c;
        if (v > alpha) alpha = v;
      } else {
        if (c < v) v = c;
        if (v < beta) beta = v;
      }
      if (alpha >= beta) break;
    }
    return v;
  }

  static void _stableSortDesc(List<(int, int)> xs, int Function((int, int)) key) {
    final keyed = [for (var i = 0; i < xs.length; i++) (key(xs[i]), i, xs[i])];
    keyed.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 - b.$2);
    for (var i = 0; i < xs.length; i++) {
      xs[i] = keyed[i].$3;
    }
  }
}
