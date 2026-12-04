import 'package:mg_physics/mg_physics.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart' show Seat;

/// specs/games/knofliky.md version 2: the pitch, integer angles and one flick through `mg_physics`
/// (specs/games/fyzika.gtt.md). Pure Dart: no Flutter here.

/// round(sin(k°) · 10000) for k = 0..90.
const _sinDeg = [
  0, 175, 349, 523, 698, 872, 1045, 1219, 1392, 1564, 1736, 1908, 2079, 2250, 2419, 2588, 2756, 2924, 3090, 3256, //
  3420, 3584, 3746, 3907, 4067, 4226, 4384, 4540, 4695, 4848, 5000, 5150, 5299, 5446, 5592, 5736, 5878, 6018, //
  6157, 6293, 6428, 6561, 6691, 6820, 6947, 7071, 7193, 7314, 7431, 7547, 7660, 7771, 7880, 7986, 8090, 8192, //
  8290, 8387, 8480, 8572, 8660, 8746, 8829, 8910, 8988, 9063, 9135, 9205, 9272, 9336, 9397, 9455, 9511, 9563, //
  9613, 9659, 9703, 9744, 9781, 9816, 9848, 9877, 9903, 9925, 9945, 9962, 9976, 9986, 9994, 9998, 10000,
];

/// A full turn in angle units (tenths of a degree).
const fullTurn = 3600;

/// sin · 10000 of [a] tenths of a degree in the first quadrant (0..900), linear between whole degrees.
int _q(int a) {
  final k = a ~/ 10, f = a % 10;
  return f == 0 ? _sinDeg[k] : _sinDeg[k] + trunc((_sinDeg[k + 1] - _sinDeg[k]) * f, 10);
}

/// sin · 10000 of [a] tenths of a degree (any integer).
int sin10k(int a) {
  final x = a % fullTurn;
  if (x <= 900) return _q(x);
  if (x <= 1800) return _q(1800 - x);
  if (x <= 2700) return -_q(x - 1800);
  return -_q(3600 - x);
}

int cos10k(int a) => sin10k(a + 900);

/// The angle (0..3599) of the direction (dx, dy); 0 for the zero vector. Spec "Úhel".
int angleOf(int dx, int dy) {
  if (dx == 0 && dy == 0) return 0;
  final ax = dx.abs(), ay = dy.abs();
  int f(int a) => ax * _q(a) - ay * _q(900 - a);
  var lo = 0, hi = 900;
  while (lo < hi) {
    final m = (lo + hi) ~/ 2;
    if (f(m) >= 0) {
      hi = m;
    } else {
      lo = m + 1;
    }
  }
  var q = lo;
  if (q > 0 && f(q - 1).abs() < f(q).abs()) q -= 1;
  if (dx >= 0 && dy >= 0) return q;
  if (dx < 0 && dy >= 0) return 1800 - q;
  if (dx < 0) return 1800 + q;
  return (3600 - q) % fullTurn;
}

class KnoflikyConfig {
  const KnoflikyConfig({
    required this.w,
    required this.h,
    required this.buttonR,
    required this.ballR,
    required this.buttonM,
    required this.ballM,
    required this.goalHalf,
    required this.goalDepth,
    required this.maxSpeed,
    required this.buttonDec,
    required this.ballDec,
    required this.eBody,
    required this.eWall,
    required this.maxSteps,
    required this.goals,
    required this.maxFlicks,
    required this.start,
    required this.aiBudget,
    required this.aiPowers,
    required this.aiScatter,
    required this.aiPowerScatter,
    required this.samplePowers,
    required this.starMargins,
    this.targetA = 1000,
    this.targetB = 1000,
  });

  factory KnoflikyConfig.fromJson(Map<String, Object?> j) {
    int i(String k) => j[k] as int;
    List<int> l(String k) => List.unmodifiable((j[k] as List).cast<int>());
    final ts = (j['targetScale'] as Map?) ?? const {};
    return KnoflikyConfig(
      w: i('w'),
      h: i('h'),
      buttonR: i('buttonR'),
      ballR: i('ballR'),
      buttonM: i('buttonM'),
      ballM: i('ballM'),
      goalHalf: i('goalHalf'),
      goalDepth: i('goalDepth'),
      maxSpeed: i('maxSpeed'),
      buttonDec: i('buttonDec'),
      ballDec: i('ballDec'),
      eBody: i('eBody'),
      eWall: i('eWall'),
      maxSteps: i('maxSteps'),
      goals: i('goals'),
      maxFlicks: i('maxFlicks'),
      start: l('start'),
      aiBudget: l('aiBudget'),
      aiPowers: l('aiPowers'),
      aiScatter: l('aiScatter'),
      aiPowerScatter: l('aiPowerScatter'),
      samplePowers: l('samplePowers'),
      starMargins: l('starMargins'),
      targetA: ts['a'] as int? ?? 1000,
      targetB: ts['b'] as int? ?? 1000,
    );
  }

  final int w, h, buttonR, ballR, buttonM, ballM, goalHalf, goalDepth, maxSpeed, buttonDec, ballDec, eBody, eWall;
  final int maxSteps, goals, maxFlicks;

  /// A's three buttons at kickoff: x0, y0, x1, y1, x2, y2; B's are turned 180° about the centre.
  final List<int> start;
  final List<int> aiBudget, aiPowers, aiScatter, aiPowerScatter, samplePowers, starMargins;

  /// Fér hra (8.4): the goal each seat attacks, in per mille of `goalHalf` (`targetScale: {a, b}`).
  final int targetA, targetB;

  int get mid => w ~/ 2;

  /// Half the mouth of the goal [defender] guards: `goalHalf` scaled by its attacker's `targetScale`.
  int goalHalfOf(Seat defender) => goalHalf * (defender == Seat.a ? targetB : targetA) ~/ 1000;

  /// Bodies at kickoff: A's buttons 0–2, B's 3–5, the ball 6 in the centre.
  List<P> get kickoff => [
    for (var i = 0; i < 3; i++) P(start[2 * i], start[2 * i + 1]),
    for (var i = 0; i < 3; i++) P(w - start[2 * i], h - start[2 * i + 1]),
    P(mid, h ~/ 2),
  ];
}

/// The vector config of `games.knofliky`.
Map<String, Object?> knoflikyConfigJson(TuningGamesKnofliky t) => {
  'w': t.w,
  'h': t.h,
  'buttonR': t.buttonR,
  'ballR': t.ballR,
  'buttonM': t.buttonM,
  'ballM': t.ballM,
  'goalHalf': t.goalHalf,
  'goalDepth': t.goalDepth,
  'maxSpeed': t.maxSpeed,
  'buttonDec': t.buttonDec,
  'ballDec': t.ballDec,
  'eBody': t.eBody,
  'eWall': t.eWall,
  'maxSteps': t.maxSteps,
  'goals': t.goals,
  'maxFlicks': t.maxFlicks,
  'start': t.start,
  'aiBudget': t.aiBudget,
  'aiPowers': t.aiPowers,
  'aiScatter': t.aiScatter,
  'aiPowerScatter': t.aiPowerScatter,
  'samplePowers': t.samplePowers,
  'starMargins': t.starMargins,
};

/// A point of the pitch in u (A's frame: A's goal line y = 0, B's y = h).
class P {
  const P(this.x, this.y);

  final int x, y;

  List<int> toJson() => [x, y];

  @override
  bool operator ==(Object other) => other is P && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

/// Index of the ball among the bodies.
const ballIndex = 6;

/// The outcome of one flick: bodies at rest and whose goal the ball fell in ('' none, 'a' = A's goal, so B scores).
typedef FlickOutcome = ({List<P> bodies, String into, int steps});

/// Walls in the spec's order: sides, end walls beside the mouths, the backs of the goals. Each mouth has its own
/// width (Fér hra, `goalHalfOf`).
List<Static> statics(KnoflikyConfig c) {
  final t = c.w, w = c.w, h = c.h, e = c.eWall;
  final la = c.mid - c.goalHalfOf(Seat.a), ra = c.mid + c.goalHalfOf(Seat.a);
  final lb = c.mid - c.goalHalfOf(Seat.b), rb = c.mid + c.goalHalfOf(Seat.b);
  return [
    RectStatic(-t, -t, 0, h + t, e),
    RectStatic(w, -t, w + t, h + t, e),
    RectStatic(-t, -t, la, 0, e),
    RectStatic(ra, -t, w + t, 0, e),
    RectStatic(la, -t, ra, -c.goalDepth, e),
    RectStatic(-t, h, lb, h + t, e),
    RectStatic(rb, h, w + t, h + t, e),
    RectStatic(lb, h + c.goalDepth, rb, h + t, e),
  ];
}

void _cap(Body b, int max) {
  final s = isqrt(b.vx * b.vx + b.vy * b.vy);
  if (s <= max) return;
  b.vx = trunc(b.vx * max, s);
  b.vy = trunc(b.vy * max, s);
}

/// Flicks body [body] (0–5) at [angle] (tenths of a degree) with [power] 1–100 and simulates until everything
/// rests, a goal falls or `maxSteps` (spec "Cvrnk"). [onStep] (UI) sees the bodies after each whole step.
FlickOutcome simulateFlick(
  KnoflikyConfig c,
  List<P> at,
  int body,
  int angle,
  int power, {
  void Function(List<Body> bodies)? onStep,
}) {
  final bodies = [
    for (var i = 0; i < at.length; i++)
      Body(x: at[i].x, y: at[i].y, r: i == ballIndex ? c.ballR : c.buttonR, m: i == ballIndex ? c.ballM : c.buttonM),
  ];
  final sp = trunc(c.maxSpeed * power, 100);
  bodies[body]
    ..vx = trunc(sp * cos10k(angle), 10000)
    ..vy = trunc(sp * sin10k(angle), 10000);
  var into = '';
  final world = World(
    bodies: bodies,
    statics: statics(c),
    eBody: c.eBody,
    dec: (i, b) => i == ballIndex ? c.ballDec : c.buttonDec,
    capture: (w) {
      final ball = w.bodies[ballIndex];
      if (ball.y + c.ballR < 0) into = 'a';
      if (ball.y - c.ballR > c.h) into = 'b';
      return into != '';
    },
    onHit: (i, j) {
      _cap(bodies[i], c.maxSpeed);
      _cap(bodies[j], c.maxSpeed);
    },
  );
  final run = simulate(world, c.maxSteps, onStep: onStep == null ? null : (w) => onStep(w.bodies));
  return (bodies: [for (final b in bodies) P(b.x, b.y)], into: into, steps: run.steps);
}
