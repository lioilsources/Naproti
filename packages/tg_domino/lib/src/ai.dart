import 'package:table_api/table_api.dart';

import 'rules.dart';

/// The AI's choice among several plays (specs/games/domino.md "AI"), from [view] of [seat] only.
DominoAction dominoBest(Map<String, Object?> view, Seat seat, int level, List<DominoAction> legal) {
  final hand = ((view['hands'] as Map)[seat.id] as List).cast<int>();
  final line = [for (final t in (view['line'] as List).cast<List>()) (t[0] as int, t[1] as int)];
  final lacks = (view['lacks'] as Map)[seat.other.id] as int;
  DominoAction? best;
  var bestV = 0;
  for (final a in legal) {
    if (a.op != DominoOp.play) continue;
    final v = _value(a, hand, line, lacks, level);
    if (best == null || v > bestV) {
      best = a;
      bestV = v;
    }
  }
  return best ?? legal.first;
}

int _value(DominoAction a, List<int> hand, List<(int, int)> line, int lacks, int level) {
  final (lo, hi) = dominoTile(a.tile);
  var v = 10 * (lo + hi);
  if (level < 3) return v;
  final rest = [...hand]..remove(a.tile);
  final next = DominoRules.placed(line, a.tile, a.right);
  final ends = {next.first.$1, next.last.$2};
  if (lo == hi) v += 15;
  final numbers = <int>{};
  var follow = 0;
  for (final id in rest) {
    final (x, y) = dominoTile(id);
    numbers
      ..add(x)
      ..add(y);
    if (ends.contains(x) || ends.contains(y)) follow++;
  }
  v += 6 * numbers.length + 8 * follow;
  if (level < 4) return v;
  for (final e in [next.first.$1, next.last.$2]) {
    if (lacks & (1 << e) != 0) v += 25;
  }
  if (level < 5) return v;
  for (final e in [next.first.$1, next.last.$2]) {
    v -= 4 * _unseen(e, rest, next);
  }
  return v;
}

/// Tiles with [n] that are neither in [hand] nor in [line].
int _unseen(int n, List<int> hand, List<(int, int)> line) {
  final seen = <int>{...hand, for (final (l, r) in line) dominoId(l, r)};
  var count = 0;
  for (var other = 0; other <= dominoTop; other++) {
    if (!seen.contains(dominoId(n, other))) count++;
  }
  return count;
}
