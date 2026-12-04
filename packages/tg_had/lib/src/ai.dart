import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_state.dart';

/// The guide's snake (specs/games/had.md, AI). One `ai.nextInt(100)` per call: below `aiMiss[L-1]` the guide does
/// not react and keeps `next`. Otherwise each direction except the reversal, `next` first then 0–3, scores
/// `1000 × min(space, aiFill[L-1]) − distance to food`; a wall or body cell scores −10⁹, a cell the other head can
/// enter next −500 from level 3. `space` is a flood fill from the new head that stops after `aiFill[L-1]` cells.
/// The first best direction wins.
int hadAiDir(HadV2State s, Seat seat, int level, Prng ai) {
  final cfg = s.config, c = cfg.base;
  final me = s.snake(seat)!;
  final miss = cfg.aiMiss.isEmpty ? 0 : cfg.aiMiss[level - 1];
  if (ai.nextInt(100) < miss) return me.next;
  final cap = cfg.aiFill.isEmpty ? 0 : cfg.aiFill[level - 1];
  int idx(int x, int y) => y * c.w + x;
  final blocked = <int>{};
  for (final m in s.snakes) {
    final cells = identical(m, me) ? m.body.sublist(0, m.body.length - 1) : m.body;
    for (final p in cells) {
      blocked.add(idx(p.$1, p.$2));
    }
  }
  bool inside(int x, int y) => x >= 0 && y >= 0 && x < c.w && y < c.h;
  final risky = <int>{};
  final other = s.snake(seat.other);
  if (other != null && level >= 3) {
    for (final d in hadDirs) {
      final x = other.head.$1 + d.$1, y = other.head.$2 + d.$2;
      if (inside(x, y)) risky.add(idx(x, y));
    }
  }
  final order = [me.next, for (var d = 0; d < 4; d++) d];
  var best = me.next, bestScore = -1 << 40;
  for (final d in order) {
    if (d == (me.dir + 2) % 4) continue;
    final x = me.head.$1 + hadDirs[d].$1, y = me.head.$2 + hadDirs[d].$2;
    var score = -1000000000;
    if (inside(x, y) && !blocked.contains(idx(x, y))) {
      final space = _fill(x, y, cap, c.w, c.h, blocked);
      score = 1000 * space - (x - s.food.$1).abs() - (y - s.food.$2).abs();
      if (risky.contains(idx(x, y))) score -= 500;
    }
    if (score > bestScore) {
      bestScore = score;
      best = d;
    }
  }
  return best;
}

/// Free cells reachable from (x, y) counting it, stopping at [cap] (0 = no search).
int _fill(int x, int y, int cap, int w, int h, Set<int> blocked) {
  if (cap <= 0) return 0;
  final seen = <int>{y * w + x};
  final queue = <int>[y * w + x];
  for (var i = 0; i < queue.length && seen.length < cap; i++) {
    final cx = queue[i] % w, cy = queue[i] ~/ w;
    for (final d in hadDirs) {
      final nx = cx + d.$1, ny = cy + d.$2;
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
      final k = ny * w + nx;
      if (blocked.contains(k) || !seen.add(k)) continue;
      queue.add(k);
      if (seen.length >= cap) break;
    }
  }
  return seen.length < cap ? seen.length : cap;
}
