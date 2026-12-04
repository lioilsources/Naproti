import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Zajíc a psi AI and evaluation (specs/games/zajic.md "AI"). Pure Dart.

/// Iterative deepening stops here when the exact search runs out of budget.
const _deepest = 40;

/// Shortest hare path to an escape point over empty points (hounds stand still; −1 if none)
/// and the number of points the hare can reach.
({int distance, int reach}) zajicHarePath(String board) {
  final start = board.indexOf('z');
  if (ZajicRules.escaped(board, start)) return (distance: 0, reach: 1);
  final dist = {start: 0};
  final queue = [start];
  var best = -1;
  for (var k = 0; k < queue.length; k++) {
    final p = queue[k];
    for (final t in zajicAdjacency[p]) {
      if (board[t] != '.' || dist.containsKey(t)) continue;
      dist[t] = dist[p]! + 1;
      if (best < 0 && ZajicRules.escaped(board, t)) best = dist[t]!;
      queue.add(t);
    }
  }
  return (distance: best, reach: dist.length);
}

/// Evaluation from the hare's side (spec "AI").
int zajicEvaluate(String board, Seat toMove, int stall, int stallLimit, int plies) {
  final w = ZajicRules.winnerOf(board, toMove, stall, stallLimit);
  if (w == Seat.b) return 1000 - plies;
  if (w == Seat.a) return -1000 + plies;
  final path = zajicHarePath(board);
  var top = 4;
  for (var i = 0; i < zajicPoints; i++) {
    if (board[i] == 'p' && zajicRow(i) < top) top = zajicRow(i);
  }
  final spread = ZajicRules.lastHoundRow(board) - top;
  final base = path.distance < 0 ? -150 + 2 * path.reach : 100 - 10 * path.distance + path.reach;
  return base + 3 * ZajicRules.moves(board, Seat.b).length + 5 * stall - 4 * spread;
}

/// The AI move of [seat] at [level] (spec "AI"); the caller checks that [seat] is to move.
ZajicAction zajicAi(ZajicState s, Seat seat, int level, Prng ai) {
  final legal = ZajicRules().legalActions(s, seat);
  if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return legal[ai.nextInt(legal.length)];
  final maxDepth = s.config.aiDepth[level - 1];
  if (maxDepth == 0) {
    // Depth 0 = play it out to the end: exact values, fastest win, slowest loss.
    final solver = _Solver(s.config.aiNodes, s.config.stallLimit);
    ZajicAction? bestAt;
    int? bestV;
    for (final a in legal) {
      final v = solver.value(
        ZajicRules.play(s.board, a.from, a.to),
        seat.other,
        ZajicRules.stallAfter(s.stall, seat, a.from, a.to),
      );
      if (v == null) break;
      if (bestV == null || (seat == Seat.b ? v > bestV : v < bestV)) {
        bestV = v;
        bestAt = a;
      }
    }
    if (!solver.exhausted && bestAt != null) return bestAt;
  }
  // Iterative deepening: the best move of the last depth searched completely within the node budget.
  final search = _Search(s.config.aiNodes, s.config.stallLimit);
  var order = legal;
  var best = legal.first;
  for (var depth = 1; depth <= (maxDepth == 0 ? _deepest : maxDepth); depth++) {
    ZajicAction? bestAt;
    int? bestV;
    for (final a in order) {
      final v = search.value(
        ZajicRules.play(s.board, a.from, a.to),
        seat.other,
        ZajicRules.stallAfter(s.stall, seat, a.from, a.to),
        depth - 1,
        s.plies + 1,
        -100000,
        100000,
      );
      if (search.exhausted) break;
      if (bestV == null || (seat == Seat.b ? v > bestV : v < bestV)) {
        bestV = v;
        bestAt = a;
      }
    }
    if (search.exhausted || bestAt == null) break;
    best = bestAt;
    order = [best, ...legal.where((a) => a != best)];
  }
  return best;
}

/// Alpha-beta over (board, seat to move, stall) with a node budget; values from the hare's side.
class _Search {
  _Search(this.budget, this.stallLimit);

  final int budget, stallLimit;
  int nodes = 0;
  bool get exhausted => nodes >= budget;

  int value(String board, Seat toMove, int stall, int depth, int plies, int alpha, int beta) {
    nodes++;
    if (depth <= 0 || exhausted || ZajicRules.winnerOf(board, toMove, stall, stallLimit) != null) {
      return zajicEvaluate(board, toMove, stall, stallLimit, plies);
    }
    final hare = toMove == Seat.b;
    var v = hare ? -100000 : 100000;
    for (final (f, t) in ZajicRules.moves(board, toMove)) {
      final c = value(
        ZajicRules.play(board, f, t),
        toMove.other,
        ZajicRules.stallAfter(stall, toMove, f, t),
        depth - 1,
        plies + 1,
        alpha,
        beta,
      );
      if (hare) {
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
}

/// Exact values from the hare's side: `±(1000 − plies to the end)`, memoised per (board, seat to move, stall).
/// The game cannot repeat a position (every hound move lowers a row or raises the stall), so the recursion ends.
/// Each new position costs one node; `value` returns null once the budget is spent.
class _Solver {
  _Solver(this.budget, this.stallLimit);

  final int budget, stallLimit;
  final _memo = <String, int>{};
  bool exhausted = false;

  int? value(String board, Seat toMove, int stall) {
    final key = '$board${toMove.id}$stall';
    final known = _memo[key];
    if (known != null) return known;
    if (_memo.length >= budget) {
      exhausted = true;
      return null;
    }
    final w = ZajicRules.winnerOf(board, toMove, stall, stallLimit);
    int v;
    if (w != null) {
      v = w == Seat.b ? 1000 : -1000;
    } else {
      final hare = toMove == Seat.b;
      v = hare ? -100000 : 100000;
      for (final (f, t) in ZajicRules.moves(board, toMove)) {
        final c = value(ZajicRules.play(board, f, t), toMove.other, ZajicRules.stallAfter(stall, toMove, f, t));
        if (c == null) return null;
        if (hare ? c > v : c < v) v = c;
      }
      v = v > 0 ? v - 1 : v + 1;
    }
    _memo[key] = v;
    return v;
  }
}
