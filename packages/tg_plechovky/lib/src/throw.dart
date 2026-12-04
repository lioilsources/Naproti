import 'package:mg_physics/mg_physics.dart';

import 'config.dart';

/// The throw of specs/games/plechovky.md v2 ("Průběh"): integer angles, the simulation over mg_physics and the
/// fall of the cans. Pure Dart: no Flutter here.

/// One can of the pyramid: where it is and whether it still stands.
class Can {
  const Can(this.x, this.y, this.up);

  final int x, y;
  final bool up;

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'up': up};
}

/// A fresh pyramid: six standing cans on their places.
List<Can> freshPyramid(PlechovkyConfig c) => List.unmodifiable([for (final h in c.homes) Can(h.x, h.y, true)]);

/// sin of [deg] degrees (−180…180) × 10000, Bhaskara's integer formula.
int sinDeg(int deg) {
  if (deg < 0) return -sinDeg(-deg);
  final p = deg * (180 - deg);
  return trunc(40000 * p, 40500 - p);
}

/// cos of [deg] degrees (−90…90) × 10000.
int cosDeg(int deg) => sinDeg(90 + deg);

/// The ball's start velocity: [angle] degrees from straight ahead (+ to the right), [power] 1–100.
({int vx, int vy}) throwVelocity(PlechovkyConfig c, int angle, int power) {
  final sp = trunc(power * c.maxSpeed, 100);
  return (vx: trunc(sp * sinDeg(angle), 10000), vy: trunc(sp * cosDeg(angle), 10000));
}

/// What one ball did: the cans after it, which fell (indices, ascending) and whether the ball left the field.
typedef ThrowOut = ({List<Can> cans, List<int> down, bool out});

/// Simulates one ball from (x, throwY) into [cans]. [onStep] (UI) sees the bodies after every step: index 0 is
/// the ball, 1–6 the cans. [ballR] is the thrower's ball radius (Fér hra), `c.ballR` by default.
ThrowOut simulateThrow(
  PlechovkyConfig c,
  List<Can> cans,
  int x,
  int angle,
  int power, {
  int? ballR,
  void Function(List<Body> bodies)? onStep,
}) {
  final v = throwVelocity(c, angle, power);
  final ball = Body(x: x, y: c.throwY, vx: v.vx, vy: v.vy, r: ballR ?? c.ballR, m: c.ballM);
  final bodies = [ball, for (final k in cans) Body(x: k.x, y: k.y, r: c.canR, m: c.canM, on: k.up)];
  final s = c.shelf;
  final world = World(
    bodies: bodies,
    statics: const [],
    eBody: c.eBody,
    dec: (i, b) => i == 0 ? c.ballDec : c.canDec,
    capture: (w) {
      // The ball leaves the field; a can whose centre leaves the shelf falls off it.
      if (ball.on && (ball.x < 0 || ball.x > c.fieldW || ball.y < 0 || ball.y > c.fieldH)) off(ball);
      for (var i = 1; i < bodies.length; i++) {
        final b = bodies[i];
        if (b.on && (b.x < s[0] || b.x > s[2] || b.y < s[1] || b.y > s[3])) off(b);
      }
      return false;
    },
  );
  simulate(world, c.maxSteps, onStep: onStep == null ? null : (w) => onStep(w.bodies));
  // A can off the shelf or pushed `topple` from its place has fallen; an upper can falls with its support.
  final homes = c.homes;
  final fell = List<bool>.filled(cans.length, false);
  for (var i = 0; i < cans.length; i++) {
    if (!cans[i].up) continue;
    final b = bodies[i + 1];
    final dx = b.x - homes[i].x, dy = b.y - homes[i].y;
    fell[i] = !b.on || dx * dx + dy * dy >= c.topple * c.topple;
  }
  for (final e in canSupports.entries) {
    if (cans[e.key].up && !fell[e.key] && e.value.any((j) => fell[j] || !cans[j].up)) fell[e.key] = true;
  }
  return (
    cans: List.unmodifiable([
      for (var i = 0; i < cans.length; i++) Can(bodies[i + 1].x, bodies[i + 1].y, cans[i].up && !fell[i]),
    ]),
    down: [
      for (var i = 0; i < cans.length; i++)
        if (fell[i]) i,
    ],
    out: !ball.on,
  );
}

/// Where the guide aims: the standing can of the lowest row closest to the pyramid's middle (first index on a
/// tie); the pyramid's middle when nothing stands.
({int x, int y}) aimTarget(PlechovkyConfig c, List<Can> cans) {
  Can? best;
  var bestKey = 0;
  for (var i = 0; i < cans.length; i++) {
    final k = cans[i];
    if (!k.up) continue;
    final key = canRow(i) * 1000000000 + (k.x - c.canX).abs();
    if (best == null || key < bestKey) {
      best = k;
      bestKey = key;
    }
  }
  return best == null ? (x: c.canX, y: c.canY) : (x: best.x, y: best.y);
}

/// The angle (−maxAngle…maxAngle, first on a tie) whose straight line from (x, throwY) passes closest to [t].
int angleTo(PlechovkyConfig c, int x, ({int x, int y}) t) {
  var best = 0, bestErr = -1;
  for (var d = -c.maxAngle; d <= c.maxAngle; d++) {
    final at = x + trunc((t.y - c.throwY) * sinDeg(d), cosDeg(d));
    final err = (at - t.x).abs();
    if (bestErr < 0 || err < bestErr) {
      best = d;
      bestErr = err;
    }
  }
  return best;
}
