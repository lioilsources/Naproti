import 'package:mg_physics/mg_physics.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

/// specs/games/petanque.md v1, "Config" and "Hod": the field, a throw and its integer simulation. Pure Dart.

class PetanqueConfig {
  const PetanqueConfig({
    required this.fieldW,
    required this.fieldH,
    required this.ballR,
    required this.ballM,
    required this.jackR,
    required this.jackM,
    required this.startInset,
    required this.jackJitter,
    required this.maxSpeed,
    required this.dec,
    required this.eBall,
    required this.eWall,
    required this.maxSteps,
    required this.angleMax,
    required this.ballsPerSide,
    required this.target,
    required this.maxRounds,
    required this.aiBudget,
    required this.aiAngleStep,
    required this.aiPowerStep,
    required this.aiAngleScatter,
    required this.aiPowerScatter,
    required this.starOpp,
    required this.sampleAngles,
    required this.samplePowers,
    this.targetA = 1000,
    this.targetB = 1000,
  });

  factory PetanqueConfig.fromJson(Map<String, Object?> j) {
    int i(String k) => j[k] as int;
    List<int> l(String k) => List.unmodifiable((j[k] as List).cast<int>());
    final ts = (j['targetScale'] as Map?) ?? const {};
    return PetanqueConfig(
      fieldW: i('fieldW'),
      fieldH: i('fieldH'),
      ballR: i('ballR'),
      ballM: i('ballM'),
      jackR: i('jackR'),
      jackM: i('jackM'),
      startInset: i('startInset'),
      jackJitter: i('jackJitter'),
      maxSpeed: i('maxSpeed'),
      dec: i('dec'),
      eBall: i('eBall'),
      eWall: i('eWall'),
      maxSteps: i('maxSteps'),
      angleMax: i('angleMax'),
      ballsPerSide: i('ballsPerSide'),
      target: i('target'),
      maxRounds: i('maxRounds'),
      aiBudget: l('aiBudget'),
      aiAngleStep: i('aiAngleStep'),
      aiPowerStep: i('aiPowerStep'),
      aiAngleScatter: l('aiAngleScatter'),
      aiPowerScatter: l('aiPowerScatter'),
      starOpp: l('starOpp'),
      sampleAngles: l('sampleAngles'),
      samplePowers: l('samplePowers'),
      targetA: ts['a'] as int? ?? 1000,
      targetB: ts['b'] as int? ?? 1000,
    );
  }

  final int fieldW, fieldH, ballR, ballM, jackR, jackM, startInset, jackJitter, maxSpeed, dec, eBall, eWall;
  final int maxSteps, angleMax, ballsPerSide, target, maxRounds, aiAngleStep, aiPowerStep;
  final List<int> aiBudget, aiAngleScatter, aiPowerScatter, starOpp, sampleAngles, samplePowers;

  /// Fér hra (8.4): how big the jack zone is for each seat's balls, per mille (`targetScale: {a, b}`).
  final int targetA, targetB;

  int targetOf(Seat seat) => seat == Seat.a ? targetA : targetB;

  /// Where [seat]'s ball starts: the middle of its own edge.
  Pt start(Seat seat) => seat == Seat.a ? (x: fieldW ~/ 2, y: startInset) : (x: fieldW ~/ 2, y: fieldH - startInset);
}

/// The vector config of `games.petanque` (rules keys only; UI keys stay in tuning).
Map<String, Object?> petanqueConfigJson(TuningGamesPetanque t) => {
  'fieldW': t.fieldW,
  'fieldH': t.fieldH,
  'ballR': t.ballR,
  'ballM': t.ballM,
  'jackR': t.jackR,
  'jackM': t.jackM,
  'startInset': t.startInset,
  'jackJitter': t.jackJitter,
  'maxSpeed': t.maxSpeed,
  'dec': t.dec,
  'eBall': t.eBall,
  'eWall': t.eWall,
  'maxSteps': t.maxSteps,
  'angleMax': t.angleMax,
  'ballsPerSide': t.ballsPerSide,
  'target': t.target,
  'maxRounds': t.maxRounds,
  'aiBudget': t.aiBudget,
  'aiAngleStep': t.aiAngleStep,
  'aiPowerStep': t.aiPowerStep,
  'aiAngleScatter': t.aiAngleScatter,
  'aiPowerScatter': t.aiPowerScatter,
  'starOpp': t.starOpp,
  'sampleAngles': t.sampleAngles,
  'samplePowers': t.samplePowers,
};

typedef Pt = ({int x, int y});

Map<String, Object?> ptJson(Pt p) => {'x': p.x, 'y': p.y};

/// A thrown ball lying on the field.
class PBall {
  const PBall(this.by, this.x, this.y);

  final Seat by;
  final int x, y;

  Map<String, Object?> toJson() => {'by': by.id, 'x': x, 'y': y};
}

/// Squared distance of a ball centre from the jack centre.
int dist2(PBall b, Pt jack) => (b.x - jack.x) * (b.x - jack.x) + (b.y - jack.y) * (b.y - jack.y);

/// The distance of [b] as the scoring sees it (Fér hra): `dist2 · s(other seat)²`, i.e. d²/s(own)² scaled by the
/// product of both squares, so that a seat with a bigger jack zone counts as closer. Same order and ties as `dist2`
/// when both scales are equal.
int scoreDist(PetanqueConfig c, PBall b, Pt jack) {
  final o = c.targetOf(b.by.other);
  return dist2(b, jack) * o * o;
}

/// The closest scoring distance ([scoreDist]) of [seat]'s balls; null when it has none on the field.
int? bestScore(PetanqueConfig c, List<PBall> balls, Pt jack, Seat seat) {
  int? m;
  for (final b in balls) {
    if (b.by != seat) continue;
    final d = scoreDist(c, b, jack);
    if (m == null || d < m) m = d;
  }
  return m;
}

/// The closest distance² of [seat]'s balls; null when it has none on the field (AI, raw distances).
int? best(List<PBall> balls, Pt jack, Seat seat) {
  int? m;
  for (final b in balls) {
    if (b.by != seat) continue;
    final d = dist2(b, jack);
    if (m == null || d < m) m = d;
  }
  return m;
}

/// The side holding the point (its ball is strictly the closest by [scoreDist]); null on a tie or an empty field.
Seat? holder(PetanqueConfig c, List<PBall> balls, Pt jack) {
  final a = bestScore(c, balls, jack, Seat.a), b = bestScore(c, balls, jack, Seat.b);
  if (a == null) return b == null ? null : Seat.b;
  if (b == null || a < b) return Seat.a;
  return b < a ? Seat.b : null;
}

/// Indexes of the holder's balls strictly closer than the other side's best (all of them when it has none).
List<int> pointBalls(PetanqueConfig c, List<PBall> balls, Pt jack) {
  final h = holder(c, balls, jack);
  if (h == null) return const [];
  final other = bestScore(c, balls, jack, h.other);
  return [
    for (var i = 0; i < balls.length; i++)
      if (balls[i].by == h && (other == null || scoreDist(c, balls[i], jack) < other)) i,
  ];
}

/// What a throw did: the jack and every ball after it rests (the new ball last).
typedef ThrowOutcome = ({Pt jack, List<PBall> balls});

/// Simulates [seat]'s throw (spec "Hod"): body 0 is the jack, then the balls in throw order, the new ball last.
/// [onStep] (UI) sees the bodies after every step.
ThrowOutcome simulateThrow(
  PetanqueConfig c,
  Pt jack,
  List<PBall> balls,
  Seat seat,
  int angle,
  int power, {
  void Function(List<Body> bodies)? onStep,
}) {
  final w = c.fieldW, h = c.fieldH, e = c.eWall;
  final s = c.start(seat);
  final bodies = [
    Body(x: jack.x, y: jack.y, r: c.jackR, m: c.jackM),
    for (final b in balls) Body(x: b.x, y: b.y, r: c.ballR, m: c.ballM),
    Body(x: s.x, y: s.y, r: c.ballR, m: c.ballM),
  ];
  final f = seat == Seat.a ? 1 : -1;
  final v = shotVelocity(s.x, s.y, s.x + f * angle, s.y + f * 1000, trunc(power * c.maxSpeed, 100))!;
  bodies.last
    ..vx = v.vx
    ..vy = v.vy;
  final world = World(
    bodies: bodies,
    statics: [
      RectStatic(-20000, -20000, 0, h + 20000, e),
      RectStatic(w, -20000, w + 20000, h + 20000, e),
      RectStatic(0, -20000, w, 0, e),
      RectStatic(0, h, w, h + 20000, e),
    ],
    eBody: c.eBall,
    dec: (_, _) => c.dec,
  );
  simulate(world, c.maxSteps, onStep: onStep == null ? null : (wd) => onStep(wd.bodies));
  return (
    jack: (x: bodies[0].x, y: bodies[0].y),
    balls: [
      for (var i = 1; i < bodies.length; i++)
        PBall(i <= balls.length ? balls[i - 1].by : seat, bodies[i].x, bodies[i].y),
    ],
  );
}
