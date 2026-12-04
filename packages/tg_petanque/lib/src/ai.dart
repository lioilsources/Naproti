import 'package:mg_physics/mg_physics.dart';
import 'package:table_api/table_api.dart';

import 'field.dart';

/// specs/games/petanque.md v1 "AI": candidate throws, each simulated and valued; the best one before scatter.
/// Pure Dart, no randomness here (the scatter is drawn by the rules from the seat's AI stream).

typedef AiThrow = ({int angle, int power});

/// Angle (thrower's frame, per 1000 forward) from [seat]'s start towards [p], clamped to ±angleMax.
int angleTo(PetanqueConfig c, Seat seat, Pt p) {
  final s = c.start(seat);
  final f = seat == Seat.a ? 1 : -1;
  final side = f * (p.x - s.x), fwd = f * (p.y - s.y);
  return clampInt(trunc(side * 1000, fwd < 1 ? 1 : fwd), -c.angleMax, c.angleMax);
}

/// Power that rolls a ball about [dist] u (v² ≈ 2 · dec · dist), 1–100.
int powerFor(PetanqueConfig c, int dist) {
  final v = isqrt(2 * c.dec * (dist < 0 ? 0 : dist));
  return clampInt((v * 100 + c.maxSpeed - 1) ~/ c.maxSpeed, 1, 100);
}

/// The ordered candidates (spec "AI" 1–3): the throw that stops in front of the jack, a hard throw at the other
/// side's closest ball, the grid around the first throw by rings, then hard throws at the other side's other balls.
List<AiThrow> aiCandidates(PetanqueConfig c, Pt jack, List<PBall> balls, Seat seat) {
  final s = c.start(seat);
  final dx = jack.x - s.x, dy = jack.y - s.y;
  final a0 = angleTo(c, seat, jack);
  final p0 = powerFor(c, isqrt(dx * dx + dy * dy) - c.ballR - c.jackR);
  const steps = [0, -1, 1, -2, 2];
  final grid = <(int, int)>[
    for (var ring = 0; ring <= 4; ring++)
      for (final i in steps)
        for (final j in steps)
          if (i.abs() + j.abs() == ring) (i, j),
  ];
  AiThrow at(int i, int j) => (
    angle: clampInt(a0 + i * c.aiAngleStep, -c.angleMax, c.angleMax),
    power: clampInt(p0 + j * c.aiPowerStep, 1, 100),
  );
  int byDistance(int x, int y) {
    final d = dist2(balls[x], jack) - dist2(balls[y], jack);
    return d != 0 ? d : x - y;
  }

  final theirs = [
    for (var k = 0; k < balls.length; k++)
      if (balls[k].by != seat) k,
  ]..sort(byDistance);
  AiThrow shot(int k) => (angle: angleTo(c, seat, (x: balls[k].x, y: balls[k].y)), power: 100);
  return [
    at(0, 0),
    if (theirs.isNotEmpty) shot(theirs.first),
    for (final (i, j) in grid.skip(1)) at(i, j),
    for (final k in theirs.skip(1)) shot(k),
  ];
}

/// Value of a field for [seat] (spec "AI" 4): points held × 10⁶ minus the distance, or the other side's.
int aiValue(List<PBall> balls, Pt jack, Seat seat) {
  final mine = best(balls, jack, seat);
  final theirs = best(balls, jack, seat.other);
  if (mine == null) return -2000000000;
  if (theirs == null || mine < theirs) {
    final n = balls.where((b) => b.by == seat && (theirs == null || dist2(b, jack) < theirs)).length;
    return 1000000 * n - isqrt(mine);
  }
  final n = balls.where((b) => b.by != seat && dist2(b, jack) < mine).length;
  return -1000000 * n - (isqrt(mine) - isqrt(theirs));
}

/// The best of the first `aiBudget[level − 1]` candidates; ties keep the earlier one.
AiThrow aiThrow(PetanqueConfig c, Pt jack, List<PBall> balls, Seat seat, int level) {
  final cands = aiCandidates(c, jack, balls, seat).take(c.aiBudget[level - 1]).toList();
  var bestT = cands.first;
  int? bestV;
  for (final t in cands) {
    final out = simulateThrow(c, jack, balls, seat, t.angle, t.power);
    final v = aiValue(out.balls, out.jack, seat);
    if (bestV == null || v > bestV) {
      bestV = v;
      bestT = t;
    }
  }
  return bestT;
}
