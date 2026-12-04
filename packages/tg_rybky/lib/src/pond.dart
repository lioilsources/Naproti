import 'package:table_api/table_api.dart';

/// Values of Rybičky (specs/games/rybky.md v2): config, fish, state, actions and result. Pure Dart.

/// Fish sizes 0, 1, 2 as named in events (`detail`) and slots (`props.fish_s|m|l`).
const sizeNames = ['s', 'm', 'l'];

List<int> _ints(Object? v, List<int> d) => (v as List?)?.cast<int>() ?? d;

class RybkyConfig {
  const RybkyConfig({
    this.gameTicks = 1800,
    this.width = 1000,
    this.height = 1400,
    this.bank = 100,
    this.out = 120,
    this.maxFish = 10,
    this.startPairs = 2,
    this.spawnEvery = 30,
    this.sizePct = const [55, 30],
    this.points = const [1, 2, 3],
    this.fishR = const [50, 65, 85],
    this.speed = const [8, 10, 12],
    this.maxVy = 4,
    this.reach = 40,
    this.reelTicks = 6,
    this.missTicks = 15,
    this.aiMissPct = const [35, 25, 15, 8, 3],
    this.aiBigPct = const [0, 30, 55, 80, 100],
    this.starLead = const [8, 3],
    this.delay = const [0, 0],
  });

  factory RybkyConfig.fromJson(Map<String, Object?> j) {
    const d = RybkyConfig();
    return RybkyConfig(
      gameTicks: j['gameTicks'] as int? ?? d.gameTicks,
      width: j['width'] as int? ?? d.width,
      height: j['height'] as int? ?? d.height,
      bank: j['bank'] as int? ?? d.bank,
      out: j['out'] as int? ?? d.out,
      maxFish: j['maxFish'] as int? ?? d.maxFish,
      startPairs: j['startPairs'] as int? ?? d.startPairs,
      spawnEvery: j['spawnEvery'] as int? ?? d.spawnEvery,
      sizePct: _ints(j['sizePct'], d.sizePct),
      points: _ints(j['points'], d.points),
      fishR: _ints(j['fishR'], d.fishR),
      speed: _ints(j['speed'], d.speed),
      maxVy: j['maxVy'] as int? ?? d.maxVy,
      reach: j['reach'] as int? ?? d.reach,
      reelTicks: j['reelTicks'] as int? ?? d.reelTicks,
      missTicks: j['missTicks'] as int? ?? d.missTicks,
      aiMissPct: _ints(j['aiMissPct'], d.aiMissPct),
      aiBigPct: _ints(j['aiBigPct'], d.aiBigPct),
      starLead: _ints(j['starLead'], d.starLead),
      delay: _ints(j['delay'], d.delay),
    );
  }

  final int gameTicks, width, height, bank, out, maxFish, startPairs, spawnEvery, maxVy, reach;
  final int reelTicks, missTicks;
  final List<int> sizePct, points, fishR, speed, aiMissPct, aiBigPct, starLead;

  /// Extra ticks before seat A, B may cast at the start and after every cast (fair play, spec v2); 0 = none.
  final List<int> delay;

  int delayOf(Seat s) => delay[s == Seat.a ? 0 : 1];

  /// The middle line: seat A owns `y >= half`, seat B `y < half`.
  int get half => height ~/ 2;

  Map<String, Object?> toJson() => {
    'gameTicks': gameTicks,
    'width': width,
    'height': height,
    'bank': bank,
    'out': out,
    'maxFish': maxFish,
    'startPairs': startPairs,
    'spawnEvery': spawnEvery,
    'sizePct': sizePct,
    'points': points,
    'fishR': fishR,
    'speed': speed,
    'maxVy': maxVy,
    'reach': reach,
    'reelTicks': reelTicks,
    'missTicks': missTicks,
    'aiMissPct': aiMissPct,
    'aiBigPct': aiBigPct,
    'starLead': starLead,
    'delay': delay,
  };
}

/// One fish: centre (x, y) in pond units of seat A's frame, velocity per tick.
class Fish {
  const Fish({
    required this.id,
    required this.size,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
  });

  final int id, size, x, y, vx, vy;

  /// One tick of swimming; it bounces off the banks (`bank` and `height − bank`).
  Fish moved(RybkyConfig c) {
    var ny = y + vy, nvy = vy;
    final lo = c.bank, hi = c.height - c.bank;
    if (ny < lo) {
      ny = 2 * lo - ny;
      nvy = -vy;
    } else if (ny > hi) {
      ny = 2 * hi - ny;
      nvy = -vy;
    }
    return Fish(id: id, size: size, x: x + vx, y: ny, vx: vx, vy: nvy);
  }

  Map<String, Object?> toJson() => {'id': id, 'size': size, 'x': x, 'y': y, 'vx': vx, 'vy': vy};
}

class RybkyState {
  const RybkyState({
    required this.config,
    required this.tick,
    required this.fish,
    required this.nextId,
    required this.nextSpawn,
    required this.scoreA,
    required this.scoreB,
    required this.caughtA,
    required this.caughtB,
    required this.readyA,
    required this.readyB,
    required this.over,
    required this.rng,
  });

  final RybkyConfig config;
  final int tick;

  /// Fish in the pond, ascending ids.
  final List<Fish> fish;
  final int nextId, nextSpawn, scoreA, scoreB, caughtA, caughtB;

  /// The tick from which the seat may cast again.
  final int readyA, readyB;
  final bool over;
  final int rng;

  int scoreOf(Seat s) => s == Seat.a ? scoreA : scoreB;
  int caughtOf(Seat s) => s == Seat.a ? caughtA : caughtB;
  int readyOf(Seat s) => s == Seat.a ? readyA : readyB;
  int get ticksLeft => config.gameTicks > tick ? config.gameTicks - tick : 0;

  RybkyState copy({
    int? tick,
    List<Fish>? fish,
    int? nextId,
    int? nextSpawn,
    int? scoreA,
    int? scoreB,
    int? caughtA,
    int? caughtB,
    int? readyA,
    int? readyB,
    bool? over,
    int? rng,
  }) => RybkyState(
    config: config,
    tick: tick ?? this.tick,
    fish: fish ?? this.fish,
    nextId: nextId ?? this.nextId,
    nextSpawn: nextSpawn ?? this.nextSpawn,
    scoreA: scoreA ?? this.scoreA,
    scoreB: scoreB ?? this.scoreB,
    caughtA: caughtA ?? this.caughtA,
    caughtB: caughtB ?? this.caughtB,
    readyA: readyA ?? this.readyA,
    readyB: readyB ?? this.readyB,
    over: over ?? this.over,
    rng: rng ?? this.rng,
  );

  RybkyState copyReady(Seat seat, int at) => seat == Seat.a ? copy(readyA: at) : copy(readyB: at);

  Map<String, Object?> toJson() => {
    'tick': tick,
    'fish': [for (final f in fish) f.toJson()],
    'nextId': nextId,
    'nextSpawn': nextSpawn,
    'score': {'a': scoreA, 'b': scoreB},
    'caught': {'a': caughtA, 'b': caughtB},
    'ready': {'a': readyA, 'b': readyB},
    'over': over,
    'rng': rng,
  };
}

enum RybkyOp { cast, tick, timeout }

/// `{by: a|b, op: cast, x, y}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class RybkyAction {
  const RybkyAction.cast(Seat this.by, this.x, this.y) : op = RybkyOp.cast, n = 0;
  const RybkyAction.tick(this.n) : by = null, op = RybkyOp.tick, x = 0, y = 0;
  const RybkyAction.timeout() : by = null, op = RybkyOp.timeout, x = 0, y = 0, n = 0;

  final Seat? by;
  final RybkyOp op;
  final int x, y, n;

  Map<String, Object?> toJson() => switch (op) {
    RybkyOp.cast => {'by': by!.id, 'op': 'cast', 'x': x, 'y': y},
    RybkyOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    RybkyOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is RybkyAction && other.by == by && other.op == op && other.x == x && other.y == y && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, x, y, n);

  @override
  String toString() => toJson().toString();
}

class RybkyResult extends TableResult {
  RybkyResult(this.scoreA, this.scoreB, this.caughtA, this.caughtB, this.starLead);

  @override
  final int scoreA, scoreB;
  final int caughtA, caughtB;
  final List<int> starLead;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars {
    final d = scoreA - scoreB;
    if (d < 0) return 0;
    if (d == 0) return 1;
    return d >= starLead[0] ? 3 : (d >= starLead[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'caught': {'a': caughtA, 'b': caughtB},
  };
}
