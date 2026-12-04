/// The n × n sliding puzzle helpers of specs/games/posuvne.md v2 (shuffle, distance, solver).
/// Pure Dart: no Flutter imports here.
library;

import 'package:table_api/table_api.dart';

/// The solved board: 1 … n² − 1 row by row from the top, the gap (0) last.
List<int> solvedBoard(int n) => [for (var i = 1; i < n * n; i++) i, 0];

bool isSolvedBoard(List<int> t) {
  for (var i = 0; i < t.length - 1; i++) {
    if (t[i] != i + 1) return false;
  }
  return t.last == 0;
}

/// Positions next to [p] on an n × n board in the order up, down, left, right (as GTT's 4 × 4 `neighbours`).
List<int> neighboursOf(int p, int n) {
  final r = p ~/ n, c = p % n;
  return [if (r > 0) p - n, if (r < n - 1) p + n, if (c > 0) p - 1, if (c < n - 1) p + 1];
}

/// GTT's shuffle on an n × n board (spec "Zamíchání"): [moves] random steps of the gap that never step back,
/// and one more when the result is solved. Returns the board, the par and the PRNG after it.
({List<int> tiles, int par, int rng}) shuffleBoard(int n, int moves, int seed) {
  final rng = Prng(seed);
  final tiles = solvedBoard(n);
  var gap = n * n - 1, last = -1, par = moves;
  void step() {
    final nb = neighboursOf(gap, n).where((p) => p != last).toList();
    final p = nb[rng.nextInt(nb.length)];
    tiles[gap] = tiles[p];
    tiles[p] = 0;
    last = gap;
    gap = p;
  }

  for (var k = 0; k < moves; k++) {
    step();
  }
  if (isSolvedBoard(tiles)) {
    step();
    par += 1;
  }
  return (tiles: tiles, par: par, rng: rng.state);
}

/// Steps of [tile] standing at [p] from its home.
int tileDistance(int tile, int p, int n) {
  final h = tile - 1;
  return (h ~/ n - p ~/ n).abs() + (h % n - p % n).abs();
}

/// Sum of the Manhattan distances of all tiles from their homes (0 = solved).
int boardDistance(List<int> t, int n) {
  var d = 0;
  for (var p = 0; p < t.length; p++) {
    if (t[p] != 0) d += tileDistance(t[p], p, n);
  }
  return d;
}

/// Tiles next to the gap, ascending (the order of `legalActions`).
List<int> movableTiles(List<int> t, int n) => [for (final p in neighboursOf(t.indexOf(0), n)) t[p]]..sort();

/// The first move of a shortest solution (IDA* with the Manhattan distance, tiles tried ascending, a tie goes to
/// the first), or null when [t] is solved or the search needs more than [budget] nodes.
int? optimalMove(List<int> t, int n, int budget) {
  final board = [...t];
  var h = boardDistance(board, n);
  if (h == 0) return null;
  var nodes = 0;
  final path = <int>[];
  const found = -1, over = -2;

  int search(int gap, int prevGap, int g, int h, int bound) {
    final f = g + h;
    if (f > bound) return f;
    if (h == 0) return found;
    if (++nodes > budget) return over;
    final order = neighboursOf(gap, n).where((p) => p != prevGap).toList()
      ..sort((x, y) => board[x].compareTo(board[y]));
    var min = 1 << 30;
    for (final p in order) {
      final tile = board[p];
      final nh = h - tileDistance(tile, p, n) + tileDistance(tile, gap, n);
      board[gap] = tile;
      board[p] = 0;
      path.add(tile);
      final r = search(p, gap, g + 1, nh, bound);
      if (r == found || r == over) return r;
      path.removeLast();
      board[p] = tile;
      board[gap] = 0;
      if (r < min) min = r;
    }
    return min;
  }

  var bound = h;
  while (true) {
    final r = search(board.indexOf(0), -1, 0, h, bound);
    if (r == found) return path.first;
    if (r == over) return null;
    bound = r;
  }
}

/// The move that brings the board closest to solved (first on a tie); the fallback when the solver runs out.
int greedyMove(List<int> t, int n) {
  final gap = t.indexOf(0);
  int? best, bestD;
  for (final tile in movableTiles(t, n)) {
    final p = t.indexOf(tile);
    final d = tileDistance(tile, gap, n) - tileDistance(tile, p, n);
    if (bestD == null || d < bestD) {
      best = tile;
      bestD = d;
    }
  }
  return best!;
}

/// The single moves for a tap at position [p]: from the gap outwards along its row or column up to [p];
/// empty when [p] is the gap or not in line with it (GTT `slideTiles` on n × n).
List<int> slideLine(List<int> t, int n, int p) {
  final gap = t.indexOf(0);
  final sameRow = p ~/ n == gap ~/ n, sameCol = p % n == gap % n;
  if (p == gap || (!sameRow && !sameCol)) return const [];
  final step = sameRow ? (p > gap ? 1 : -1) : (p > gap ? n : -n);
  return [for (var q = gap + step; q != p + step; q += step) t[q]];
}
