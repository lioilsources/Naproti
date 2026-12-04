import 'package:mg_physics/mg_physics.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// specs/games/minigolf.md "AI": a fixed list of candidate putts (the legal actions of the contract) and a
/// greedy search over the first `aiBudget[level − 1]` of them, each simulated without scatter. Integers only.

/// Sixteen compass directions, per mille (cos, sin of k × 22.5°).
const _compass = [
  (1000, 0), (924, 383), (707, 707), (383, 924), (0, 1000), (-383, 924), (-707, 707), (-924, 383), //
  (-1000, 0), (-924, -383), (-707, -707), (-383, -924), (0, -1000), (383, -924), (707, -707), (924, -383),
];

/// Power that rolls a ball about [d] u on grass: v² ≈ 2 · dec · d, power = ⌈v · 100 / maxSpeed⌉.
int rollPower(MinigolfTableConfig c, int d) {
  final v = isqrt(2 * c.base.dec * d);
  return clampInt((v * 100 + c.base.maxSpeed - 1) ~/ c.base.maxSpeed, 1, 100);
}

/// The candidate putts of [seat] in a fixed order: at the cup with `aiCupOffsets` added to the rolling power,
/// beside the cup (± `aiSides` u across) with the first two offsets, then the compass with `aiPowers`.
List<MinigolfV2Action> candidatePutts(MinigolfV2State s, Seat seat) {
  final c = s.config;
  final b = s.ball(seat);
  if (b.done) return const [];
  final h = c.hole(s.hole);
  final out = <MinigolfV2Action>[];
  void add(int x, int y, int p) {
    final a = MinigolfV2Action.putt(seat, x, y, clampInt(p, 1, 100));
    if ((x != b.x || y != b.y) && !out.contains(a)) out.add(a);
  }

  final dx = h.cx - b.x, dy = h.cy - b.y;
  final p0 = rollPower(c, isqrt(dx * dx + dy * dy));
  for (final o in c.aiCupOffsets) {
    add(h.cx, h.cy, p0 + o);
  }
  for (final side in c.aiSides) {
    for (final sign in const [-1, 1]) {
      for (final o in c.aiCupOffsets.take(2)) {
        add(h.cx + sign * side, h.cy, p0 + o);
      }
    }
  }
  for (final (cx, sy) in _compass) {
    for (final p in c.aiPowers) {
      add(b.x + cx * 100, b.y + sy * 100, p);
    }
  }
  return out;
}

/// The putt without scatter (no rng): what the guide expects to happen.
({PuttEnd end, int x, int y}) plainPutt(MinigolfV2State s, MinigolfV2Action a) {
  final b = s.ball(a.by!);
  final n = normalizedAim(b.x, b.y, a.x, a.y)!;
  final v = shotVelocity(b.x, b.y, n.x, n.y, trunc(a.power * s.config.base.maxSpeed, 100))!;
  return simulatePutt(s.config.baseOf(a.by!), s.config.hole(s.hole), b.x, b.y, (vx: v.vx, vy: v.vy));
}

/// Cost of an outcome: in the cup 0, water worst, otherwise the squared distance to the cup (+1).
int _cost(MinigolfV2State s, ({PuttEnd end, int x, int y}) o) {
  if (o.end == PuttEnd.cup) return 0;
  if (o.end == PuttEnd.water) return 1 << 62;
  final h = s.config.hole(s.hole);
  final dx = (o.x - h.cx) ~/ 100, dy = (o.y - h.cy) ~/ 100;
  return dx * dx + dy * dy + 1;
}

/// Simulates the first `aiBudget[level − 1]` candidates and picks with [ai] one of the `aiPick[level − 1]`
/// cheapest (ties in candidate order). Level 5 picks the cheapest.
MinigolfV2Action bestPutt(MinigolfV2State s, Seat seat, int level, Prng ai) {
  final c = s.config;
  final l = clampInt(level, 1, 5) - 1;
  final all = candidatePutts(s, seat).take(c.aiBudget[l]).toList();
  final cost = [for (final a in all) _cost(s, plainPutt(s, a))];
  final order = List.generate(all.length, (i) => i)
    ..sort((i, j) => cost[i] != cost[j] ? cost[i].compareTo(cost[j]) : i.compareTo(j));
  final k = clampInt(c.aiPick[l], 1, order.length);
  return all[order[ai.nextInt(k)]];
}
