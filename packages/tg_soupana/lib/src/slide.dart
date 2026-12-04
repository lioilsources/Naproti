import 'package:mg_physics/mg_physics.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// The physics, scoring and AI of Šoupaná (specs/games/soupana.md v2 "Průběh", "AI"). Pure Dart, integers only.

/// A stone on the field, rules frame (target at (0, 0), seat A's edge at negative y). [id] = throw index in the end.
class Stone {
  const Stone(this.id, this.seat, this.x, this.y);

  factory Stone.fromJson(Map<String, Object?> j) =>
      Stone(j['id'] as int, Seat.fromId(j['seat'] as String), j['x'] as int, j['y'] as int);

  final int id;
  final Seat seat;
  final int x, y;

  int get d2 => x * x + y * y;

  Map<String, Object?> toJson() => {'id': id, 'seat': seat.id, 'x': x, 'y': y};
}

/// Where a seat's stone starts: on the centre line, `start_y` from the target towards the seat's edge.
({int x, int y}) startOf(SoupanaConfig c, Seat seat) => (x: 0, y: seat == Seat.a ? -c.startY : c.startY);

/// The outcome of one throw: the stones left on the field (by id) and the ids that went off.
typedef SlideOutcome = ({List<Stone> stones, List<int> out});

/// One throw ("Hod"): the new stone [id] of [seat] slides with [angle] and [power] among [stones]. [onStep] (UI)
/// sees the bodies after each whole step; the new stone is the last body.
SlideOutcome slide(
  SoupanaConfig c,
  List<Stone> stones,
  Seat seat,
  int id,
  int angle,
  int power, {
  void Function(List<Body> bodies)? onStep,
}) {
  final halfW = c.fieldW ~/ 2, halfH = c.fieldH ~/ 2;
  final bodies = [for (final s in stones) Body(x: s.x, y: s.y, r: c.stoneR)];
  final st = startOf(c, seat);
  final thrown = Body(x: st.x, y: st.y, r: c.stoneR);
  final fwd = seat == Seat.a ? 1 : -1;
  final v = shotVelocity(st.x, st.y, st.x + fwd * angle * 100, st.y + fwd * 100000, trunc(power * c.maxSpeed, 100))!;
  thrown
    ..vx = v.vx
    ..vy = v.vy;
  bodies.add(thrown);
  final world = World(
    bodies: bodies,
    statics: const [],
    eBody: c.eStone,
    dec: (_, _) => c.dec,
    capture: (w) {
      for (final b in w.bodies) {
        if (b.on && (b.x.abs() > halfW || b.y.abs() > halfH)) off(b);
      }
      return false;
    },
  );
  simulate(world, c.maxSteps, onStep: onStep == null ? null : (w) => onStep(w.bodies));
  final ids = [for (final s in stones) s.id, id];
  final seats = [for (final s in stones) s.seat, seat];
  final left = <Stone>[];
  final out = <int>[];
  for (var i = 0; i < bodies.length; i++) {
    final b = bodies[i];
    if (b.on && b.y.abs() <= c.zoneY) {
      left.add(Stone(ids[i], seats[i], b.x, b.y));
    } else {
      out.add(ids[i]);
    }
  }
  return (stones: left, out: out);
}

/// True when [s] touches the target (of its seat: Fér hra may make it bigger, `targetScale`).
bool inHouse(SoupanaConfig c, Stone s) {
  final r = c.houseOf(s.seat) + c.stoneR;
  return s.d2 <= r * r;
}

/// The end's score ("Bodování"): the seat with the stone closest to the centre gets one point for each of its
/// stones in the target closer than the other seat's best one there; null for no stone in the target or a tie.
({Seat seat, int n, List<int> ids})? endScore(SoupanaConfig c, List<Stone> stones) {
  final inside = [
    for (final s in stones)
      if (inHouse(c, s)) s,
  ];
  int? best(Seat seat) {
    int? m;
    for (final s in inside) {
      if (s.seat == seat && (m == null || s.d2 < m)) m = s.d2;
    }
    return m;
  }

  final a = best(Seat.a), b = best(Seat.b);
  if (a == null && b == null) return null;
  if (a != null && b != null && a == b) return null;
  final w = b == null || (a != null && a < b) ? Seat.a : Seat.b;
  final limit = w == Seat.a ? b : a;
  final ids = [
    for (final s in inside)
      if (s.seat == w && (limit == null || s.d2 < limit)) s.id,
  ];
  return (seat: w, n: ids.length, ids: ids);
}

/// The straight free slide of a stone thrown with [power] (u): the step sums v, v − dec, … while positive.
int freeSlide(SoupanaConfig c, int power) {
  var v = trunc(power * c.maxSpeed, 100);
  var d = 0;
  while (v > 0) {
    d += v;
    v = v <= c.dec ? 0 : v - c.dec;
  }
  return d;
}

/// The smallest power whose free slide reaches [dist], else 100.
int drawPower(SoupanaConfig c, int dist) {
  for (var p = 1; p <= 100; p++) {
    if (freeSlide(c, p) >= dist) return p;
  }
  return 100;
}

/// The value of [stones] for [seat] if the end stopped now ("AI", hodnocení).
int evaluate(SoupanaConfig c, List<Stone> stones, Seat seat) {
  final e = endScore(c, stones);
  var v = e == null ? 0 : (e.seat == seat ? 1000 : -1000) * e.n;
  int? own;
  for (final s in stones) {
    if (!inHouse(c, s)) continue;
    v += s.seat == seat ? 50 : -50;
    if (s.seat == seat && (own == null || s.d2 < own)) own = s.d2;
  }
  if (own != null) v -= isqrt(own) ~/ 100;
  return v;
}

/// The AI throw ("AI"): aimed candidates, then `ai_candidates[L-1]` random ones from [ai], each simulated; the
/// best value wins (first on a tie), then the level's scatter from [ai].
({int angle, int power}) aiThrow(SoupanaConfig c, List<Stone> stones, Seat seat, int id, int level, Prng ai) {
  final amax = c.angleMax;
  int clampA(int a) => clampInt(a, -amax, amax);
  final cands = <({int angle, int power})>[(angle: 0, power: drawPower(c, c.startY))];
  final st = startOf(c, seat);
  final fwd = seat == Seat.a ? 1 : -1;
  for (final s in stones) {
    final f = (s.y - st.y) * fwd, l = s.x * fwd;
    if (f <= 0) continue;
    final dist = isqrt(f * f + l * l);
    final angle = clampA(trunc(l * 1000, f));
    final base = drawPower(c, dist);
    for (final extra in [c.aiHitPower ~/ 2, c.aiHitPower]) {
      cands.add((angle: angle, power: clampInt(base + extra, 1, 100)));
    }
  }
  final lo = drawPower(c, c.startY - c.zoneY), hi = drawPower(c, c.startY + c.zoneY);
  for (var i = 0; i < c.aiCandidates[level - 1]; i++) {
    final angle = ai.nextInt(2 * amax + 1) - amax;
    cands.add((angle: angle, power: lo + ai.nextInt(hi - lo + 1)));
  }
  var best = cands.first;
  int? bestV;
  for (final t in cands) {
    final v = evaluate(c, slide(c, stones, seat, id, t.angle, t.power).stones, seat);
    if (bestV == null || v > bestV) {
      bestV = v;
      best = t;
    }
  }
  final sa = c.aiScatterAngle[level - 1], sp = c.aiScatterPower[level - 1];
  final angle = clampA(best.angle + ai.nextInt(2 * sa + 1) - sa);
  final power = clampInt(best.power + ai.nextInt(2 * sp + 1) - sp, 1, 100);
  return (angle: angle, power: power);
}
