import 'package:table_api/table_api.dart';

/// Pinkání, specs/games/pinkani.md version 2: config, state, actions and result of the pure rules (rules.dart).
/// Integers only. Pure Dart: no Flutter here (a test checks it).

/// Integer square root (floor) of [n] ≥ 0 (Newton, integers only).
int isqrtInt(int n) {
  if (n <= 0) return 0;
  var x = n, y = (x + 1) ~/ 2;
  while (y < x) {
    x = y;
    y = (x + n ~/ x) ~/ 2;
  }
  return x;
}

class PinkaniConfig {
  const PinkaniConfig({
    this.w = 6000,
    this.h = 10000,
    this.ballR = 150,
    this.paddleHalf = 700,
    this.paddleY = 700,
    this.speedStart = 70,
    this.speedStep = 6,
    this.speedMax = 180,
    this.bend = 800,
    this.serveBend = 400,
    this.aiError = const [1500, 1100, 800, 500, 300],
    this.aiAttack = const [0, 150, 300, 450, 600],
    this.points = 7,
    this.pointPause = 60,
    this.rallyStreak = 10,
    this.starMargins = const [5, 3],
    this.speedA = 500,
    this.speedB = 500,
    int? halfA,
    int? halfB,
  }) : halfA = halfA ?? paddleHalf,
       halfB = halfB ?? paddleHalf;

  factory PinkaniConfig.fromJson(Map<String, Object?> j) {
    const d = PinkaniConfig();
    int i(String k, int v) => j[k] as int? ?? v;
    List<int> l(String k, List<int> v) => (j[k] as List?)?.cast<int>() ?? v;
    return PinkaniConfig(
      w: i('w', d.w),
      h: i('h', d.h),
      ballR: i('ballR', d.ballR),
      paddleHalf: i('paddleHalf', d.paddleHalf),
      paddleY: i('paddleY', d.paddleY),
      speedStart: i('speedStart', d.speedStart),
      speedStep: i('speedStep', d.speedStep),
      speedMax: i('speedMax', d.speedMax),
      bend: i('bend', d.bend),
      serveBend: i('serveBend', d.serveBend),
      aiError: l('aiError', d.aiError),
      aiAttack: l('aiAttack', d.aiAttack),
      points: i('points', d.points),
      pointPause: i('pointPause', d.pointPause),
      rallyStreak: i('rallyStreak', d.rallyStreak),
      starMargins: l('starMargins', d.starMargins),
      speedA: i('speedA', d.speedA),
      speedB: i('speedB', d.speedB),
      halfA: j['halfA'] as int?,
      halfB: j['halfB'] as int?,
    );
  }

  final int w, h, ballR, paddleHalf, paddleY, speedStart, speedStep, speedMax, bend, serveBend;

  /// Per AI level 1..5: aim error at most, and how far off the paddle centre the guide aims to angle the ball.
  final List<int> aiError, aiAttack;
  final int points, pointPause, rallyStreak;
  final List<int> starMargins;

  /// Top paddle speed per tick of each seat (human or guide; fair play slows the stronger seat).
  final int speedA, speedB;

  /// Half width of each seat's paddle (version 2, fair play): `paddleHalf` unless the config narrows one.
  final int halfA, halfB;

  int speedOf(Seat s) => s == Seat.a ? speedA : speedB;
  int halfOf(Seat s) => s == Seat.a ? halfA : halfB;

  /// The line the ball's centre touches a seat's paddle on.
  int lineOf(Seat s) => s == Seat.a ? paddleY + ballR : h - paddleY - ballR;

  /// A paddle centre of [seat] always stays on the field.
  int clipPaddle(int x, Seat seat) {
    final half = halfOf(seat);
    return x < half ? half : (x > w - half ? w - half : x);
  }
}

class PinkaniBall {
  const PinkaniBall(this.x, this.y, this.vx, this.vy);

  final int x, y, vx, vy;

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'vx': vx, 'vy': vy};
}

class PinkaniPaddle {
  const PinkaniPaddle(this.x, this.tx);

  final int x, tx;

  Map<String, Object?> toJson() => {'x': x, 'tx': tx};
}

class PinkaniState {
  const PinkaniState({
    required this.config,
    required this.tick,
    required this.ball,
    required this.a,
    required this.b,
    required this.scoreA,
    required this.scoreB,
    required this.speed,
    required this.hits,
    required this.serves,
    required this.pause,
    required this.over,
    required this.rng,
  });

  final PinkaniConfig config;
  final int tick;
  final PinkaniBall ball;
  final PinkaniPaddle a, b;
  final int scoreA, scoreB;

  /// Ball speed per tick for the next hit or serve; `hits` = paddle hits in this rally.
  final int speed, hits;

  /// Number of the current serve from 0: serve k flies to seat A when k is even, to B when odd.
  final int serves;
  final int pause;
  final bool over;
  final int rng;

  PinkaniPaddle paddle(Seat s) => s == Seat.a ? a : b;
  int scoreOf(Seat s) => s == Seat.a ? scoreA : scoreB;

  /// The seat the current serve flies (or flew) to.
  Seat get receiver => serves.isEven ? Seat.a : Seat.b;

  PinkaniState copyWith({PinkaniPaddle? a, PinkaniPaddle? b, bool? over}) => PinkaniState(
    config: config,
    tick: tick,
    ball: ball,
    a: a ?? this.a,
    b: b ?? this.b,
    scoreA: scoreA,
    scoreB: scoreB,
    speed: speed,
    hits: hits,
    serves: serves,
    pause: pause,
    over: over ?? this.over,
    rng: rng,
  );

  Map<String, Object?> toJson() => {
    'tick': tick,
    'ball': ball.toJson(),
    'a': a.toJson(),
    'b': b.toJson(),
    'score': {'a': scoreA, 'b': scoreB},
    'speed': speed,
    'hits': hits,
    'serves': serves,
    'pause': pause,
    'over': over,
    'rng': rng,
  };
}

enum PinkaniOp { move, tick, timeout }

/// `{by: a|b, op: move, x}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class PinkaniAction {
  const PinkaniAction.move(Seat this.by, this.x) : op = PinkaniOp.move, n = 0;
  const PinkaniAction.tick(this.n) : by = null, op = PinkaniOp.tick, x = 0;
  const PinkaniAction.timeout() : by = null, op = PinkaniOp.timeout, x = 0, n = 0;

  final Seat? by;
  final PinkaniOp op;
  final int x, n;

  Map<String, Object?> toJson() => switch (op) {
    PinkaniOp.move => {'by': by!.id, 'op': 'move', 'x': x},
    PinkaniOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    PinkaniOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is PinkaniAction && other.by == by && other.op == op && other.x == x && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, x, n);

  @override
  String toString() => toJson().toString();
}

class PinkaniResult extends TableResult {
  PinkaniResult(this.scoreA, this.scoreB, this.margins);

  @override
  final int scoreA, scoreB;
  final List<int> margins;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars {
    final d = scoreA - scoreB;
    if (d <= 0) return 0;
    return d >= margins[0] ? 3 : (d >= margins[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => baseJson();
}
