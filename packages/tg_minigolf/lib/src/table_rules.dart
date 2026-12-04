import 'package:mg_physics/mg_physics.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'rules.dart';

/// specs/games/minigolf.md, version 3: two balls on the course, strokes alternate; each seat may have its own cup
/// radius (`cupRA` / `cupRB`, "Fér hra"). Every putt is GTT's putt
/// (rules.dart: velocity with scatter, `simulatePutt`, splash, cup, stroke cap) for the ball of the seat to move;
/// the balls do not touch each other. Pure Dart: no Flutter here.

class MinigolfTableConfig {
  MinigolfTableConfig(
    this.base, {
    required this.scatterA,
    required this.scatterB,
    required this.players,
    required this.aiBudget,
    required this.aiCupOffsets,
    required this.aiSides,
    required this.aiPowers,
    required this.aiPick,
    int? cupRA,
    int? cupRB,
  }) : holes = List.unmodifiable(base.holes.map(Hole.parse)),
       cupRA = cupRA ?? base.cupR,
       cupRB = cupRB ?? base.cupR {
    _baseA = _withCup(base, this.cupRA);
    _baseB = _withCup(base, this.cupRB);
  }

  /// The rules config of the UI: humans putt with [TuningGamesMinigolf.humanScatter] unless given otherwise;
  /// [cupRA] / [cupRB] are the cup radius (u) of each seat's putts (default `cup_r`).
  factory MinigolfTableConfig.fromTuning(
    TuningGamesMinigolf g, {
    int? scatterA,
    int? scatterB,
    int? cupRA,
    int? cupRB,
  }) => MinigolfTableConfig(
    MinigolfConfig.fromTuning(g, 1),
    cupRA: cupRA,
    cupRB: cupRB,
    scatterA: scatterA ?? g.humanScatter,
    scatterB: scatterB ?? g.humanScatter,
    players: 2,
    aiBudget: List.unmodifiable(g.aiBudget),
    aiCupOffsets: List.unmodifiable(g.aiCupOffsets),
    aiSides: List.unmodifiable(g.aiSides),
    aiPowers: List.unmodifiable(g.aiPowers),
    aiPick: List.unmodifiable(g.aiPick),
  );

  factory MinigolfTableConfig.fromJson(Map<String, Object?> j) {
    List<int> l(String k) => List.unmodifiable((j[k] as List).cast<int>());
    return MinigolfTableConfig(
      MinigolfConfig.fromJson({
        'level': 1,
        'scatter': const [0],
        ...j,
      }),
      scatterA: j['scatterA'] as int,
      scatterB: j['scatterB'] as int,
      cupRA: j['cupRA'] as int?,
      cupRB: j['cupRB'] as int?,
      players: (j['players'] as int?) ?? 2,
      aiBudget: l('aiBudget'),
      aiCupOffsets: l('aiCupOffsets'),
      aiSides: l('aiSides'),
      aiPowers: l('aiPowers'),
      aiPick: l('aiPick'),
    );
  }

  final MinigolfConfig base;
  final List<Hole> holes;
  final int scatterA, scatterB;

  /// 2 = both seats putt; 1 = only seat A (GTT's solo round, used to replay `vectors/gtt/minigolf.json`).
  final int players;
  final List<int> aiBudget, aiCupOffsets, aiSides, aiPowers, aiPick;

  /// Cup radius (u) of each seat's putts (version 3, "Fér hra" 8.4); default the base `cupR`.
  final int cupRA, cupRB;
  late final MinigolfConfig _baseA, _baseB;

  int scatterOf(Seat s) => s == Seat.a ? scatterA : scatterB;
  int cupROf(Seat s) => s == Seat.a ? cupRA : cupRB;

  /// The vendored putt config for [s]'s putts: [base] with the seat's cup radius.
  MinigolfConfig baseOf(Seat s) => s == Seat.a ? _baseA : _baseB;

  static MinigolfConfig _withCup(MinigolfConfig c, int cupR) => cupR == c.cupR
      ? c
      : MinigolfConfig(
          level: c.level,
          holes: c.holes,
          ballR: c.ballR,
          cupR: cupR,
          cupSpeed: c.cupSpeed,
          maxSpeed: c.maxSpeed,
          dec: c.dec,
          sandDec: c.sandDec,
          eWall: c.eWall,
          eBumper: c.eBumper,
          maxSteps: c.maxSteps,
          maxStrokes: c.maxStrokes,
          scatter: c.scatter,
          starOver: c.starOver,
        );
  Hole hole(int n) => holes[n - 1];
}

/// One seat's ball on the hole being played; [done] = holed or picked up after the stroke cap.
class Ball {
  const Ball({required this.x, required this.y, required this.strokes, required this.done, required this.scores});

  final int x, y, strokes;
  final bool done;
  final List<int> scores;

  int get total => scores.fold(0, (a, b) => a + b);

  Ball copyWith({int? x, int? y, int? strokes, bool? done, List<int>? scores}) => Ball(
    x: x ?? this.x,
    y: y ?? this.y,
    strokes: strokes ?? this.strokes,
    done: done ?? this.done,
    scores: scores ?? this.scores,
  );

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'strokes': strokes, 'done': done, 'scores': scores};
}

/// How the last putt ended: `rest`, `water`, `cup`, `cap` (picked up), or empty before the first putt.
class MinigolfV2State {
  const MinigolfV2State({
    required this.config,
    required this.hole,
    required this.turn,
    required this.a,
    required this.b,
    required this.last,
    required this.over,
    required this.rng,
  });

  final MinigolfTableConfig config;
  final int hole;
  final Seat turn;
  final Ball a, b;
  final String last;
  final bool over;
  final int rng;

  Ball ball(Seat s) => s == Seat.a ? a : b;

  MinigolfV2State copyWith({int? hole, Seat? turn, Ball? a, Ball? b, String? last, bool? over, int? rng}) =>
      MinigolfV2State(
        config: config,
        hole: hole ?? this.hole,
        turn: turn ?? this.turn,
        a: a ?? this.a,
        b: b ?? this.b,
        last: last ?? this.last,
        over: over ?? this.over,
        rng: rng ?? this.rng,
      );

  MinigolfV2State withBall(Seat s, Ball v) => s == Seat.a ? copyWith(a: v) : copyWith(b: v);

  Map<String, Object?> toJson() => {
    'hole': hole,
    'turn': turn.id,
    'a': a.toJson(),
    'b': b.toJson(),
    'last': last,
    'over': over,
    'rng': rng,
  };
}

/// `{by: a|b, op: putt, x, y, power}` (aim point in u, power 1–100) or `{by: timeout}`.
class MinigolfV2Action {
  const MinigolfV2Action.putt(Seat this.by, this.x, this.y, this.power);
  const MinigolfV2Action.timeout() : by = null, x = 0, y = 0, power = 0;

  final Seat? by;
  final int x, y, power;

  bool get isPutt => by != null;

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': 'putt', 'x': x, 'y': y, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is MinigolfV2Action && other.by == by && other.x == x && other.y == y && other.power == power;

  @override
  int get hashCode => Object.hash(by, x, y, power);

  @override
  String toString() => toJson().toString();
}

class MinigolfV2Result extends TableResult {
  MinigolfV2Result(this.s);

  final MinigolfV2State s;

  /// Holes both seats finished; a timeout compares only those.
  int get _common => s.config.players == 1 ? s.a.scores.length : [s.a.scores.length, s.b.scores.length].reduce(_min);
  static int _min(int x, int y) => x < y ? x : y;
  int _sum(List<int> l) => l.take(_common).fold(0, (x, y) => x + y);

  @override
  int get scoreA => _sum(s.a.scores);
  @override
  int get scoreB => s.config.players == 1 ? 0 : _sum(s.b.scores);

  /// Par of the holes seat A finished.
  int get par => [for (var i = 0; i < s.a.scores.length; i++) s.config.hole(i + 1).par].fold(0, (x, y) => x + y);

  /// GTT's stars for seat A: only a full round, strokes over par against `starOver`.
  @override
  int get stars {
    if (s.a.scores.length < 6) return 0;
    final over = s.a.total - par, so = s.config.base.starOver;
    return over <= so[0] ? 3 : (over <= so[1] ? 2 : (over <= so[2] ? 1 : 0));
  }

  /// Fewer strokes wins; with one player seat A wins with at least one star (GTT).
  @override
  Seat? get winner {
    if (s.config.players == 1) return stars >= 1 ? Seat.a : Seat.b;
    return scoreA == scoreB ? null : (scoreA < scoreB ? Seat.a : Seat.b);
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'scores': {'a': s.a.scores, 'b': s.b.scores},
    'par': par,
  };
}

class MinigolfTable extends TableRules<MinigolfV2State, MinigolfV2Action, MinigolfV2Result> {
  @override
  String get id => 'minigolf';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  MinigolfV2State init(Map<String, Object?> config, int seed) => start(MinigolfTableConfig.fromJson(config), seed);

  MinigolfV2State start(MinigolfTableConfig c, int seed) {
    final h = c.hole(1);
    final tee = Ball(x: h.sx, y: h.sy, strokes: 0, done: false, scores: const []);
    return MinigolfV2State(
      config: c,
      hole: 1,
      turn: Seat.a,
      a: tee,
      b: c.players == 1 ? tee.copyWith(done: true) : tee,
      last: '',
      over: false,
      rng: Prng(seed).state,
    );
  }

  /// Hole n starts with A when odd, with B when even (only A with one player).
  Seat _starter(MinigolfTableConfig c, int hole) => c.players == 1 || hole.isOdd ? Seat.a : Seat.b;

  @override
  Seat? toMove(MinigolfV2State s) => s.over ? null : s.turn;

  bool legal(MinigolfV2State s, MinigolfV2Action a) {
    if (s.over || !a.isPutt || a.by != s.turn || s.ball(a.by!).done) return false;
    final b = s.ball(a.by!);
    return a.power >= 1 && a.power <= 100 && !(a.x == b.x && a.y == b.y);
  }

  @override
  List<MinigolfV2Action> legalActions(MinigolfV2State s, Seat seat) =>
      s.over || seat != s.turn ? const [] : candidatePutts(s, seat);

  /// GTT's velocity with the seat's scatter (rng: ex, then ey); returns the new rng too.
  ({int vx, int vy, int rng}) velocity(MinigolfV2State s, MinigolfV2Action a) {
    final b = s.ball(a.by!);
    final sc = s.config.scatterOf(a.by!);
    final r = withRng(s.rng, (p) {
      final n = normalizedAim(b.x, b.y, a.x, a.y)!;
      final ex = p.nextInt(2 * sc + 1) - sc;
      final ey = p.nextInt(2 * sc + 1) - sc;
      return shotVelocity(b.x, b.y, n.x + ex, n.y + ey, trunc(a.power * s.config.base.maxSpeed, 100))!;
    });
    return (vx: r.value.vx, vy: r.value.vy, rng: r.rng);
  }

  /// The putt's simulation; [onStep] (UI) sees the ball after every step.
  ({PuttEnd end, int x, int y, int rng}) simulate(
    MinigolfV2State s,
    MinigolfV2Action a, {
    void Function(Body ball)? onStep,
  }) {
    final v = velocity(s, a);
    final b = s.ball(a.by!);
    final out = simulatePutt(s.config.baseOf(a.by!), s.config.hole(s.hole), b.x, b.y, (
      vx: v.vx,
      vy: v.vy,
    ), onStep: onStep);
    return (end: out.end, x: out.x, y: out.y, rng: v.rng);
  }

  @override
  MinigolfV2State apply(MinigolfV2State s, MinigolfV2Action a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (!a.isPutt) return s.copyWith(over: true);
    if (!legal(s, a)) throw IllegalAction(id, a.toJson());
    final seat = a.by!;
    final out = simulate(s, a);
    final before = s.ball(seat);
    // GTT `settle`: splash = penalty stroke and back; cup; stroke cap.
    var b = before.copyWith(strokes: before.strokes + 1, x: out.x, y: out.y);
    var last = 'rest';
    if (out.end == PuttEnd.water) {
      b = b.copyWith(strokes: b.strokes + 1, x: before.x, y: before.y);
      last = 'water';
    }
    final cap = s.config.base.maxStrokes;
    if (out.end == PuttEnd.cup) {
      b = b.copyWith(done: true, scores: List.unmodifiable([...b.scores, b.strokes]));
      last = 'cup';
    } else if (b.strokes >= cap) {
      b = b.copyWith(done: true, scores: List.unmodifiable([...b.scores, cap + 1]));
      last = 'cap';
    }
    var n = s.withBall(seat, b).copyWith(rng: out.rng, last: last);
    if (n.a.done && n.b.done) return _nextHole(n);
    final other = n.ball(seat.other);
    return n.copyWith(turn: other.done ? seat : seat.other);
  }

  MinigolfV2State _nextHole(MinigolfV2State s) {
    final c = s.config;
    if (s.hole >= 6) {
      return s.copyWith(hole: 7, a: s.a.copyWith(strokes: 0), b: s.b.copyWith(strokes: 0), over: true);
    }
    final h = c.hole(s.hole + 1);
    Ball tee(Ball b, bool done) => b.copyWith(x: h.sx, y: h.sy, strokes: 0, done: done);
    return s.copyWith(hole: s.hole + 1, turn: _starter(c, s.hole + 1), a: tee(s.a, false), b: tee(s.b, c.players == 1));
  }

  @override
  MinigolfV2Action aiAction(MinigolfV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return bestPutt(s, seat, level, ai);
  }

  @override
  MinigolfV2Result? result(MinigolfV2State s) => s.over ? MinigolfV2Result(s) : null;

  @override
  List<GameEvent> events(MinigolfV2State prev, MinigolfV2Action a, MinigolfV2State next) {
    final out = <GameEvent>[];
    if (a.isPutt) {
      final seat = a.by!;
      final b = next.ball(seat);
      switch (next.last) {
        case 'cup':
          final score = b.scores.last;
          out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [score], detail: score == 1 ? 'ace' : ''));
        case 'water' || 'cap':
          out.add(GameEvent(GameEventType.missed, seat: seat, detail: next.last));
        default:
          out.add(GameEvent(GameEventType.moved, seat: seat, cells: [b.x, b.y]));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// `score` when the putt (without scatter) drops, `risk` when it splashes, otherwise `generic`.
  @override
  HintReason explain(MinigolfV2State s, MinigolfV2Action action) {
    if (!legal(s, action)) return HintReason.generic;
    return switch (plainPutt(s, action).end) {
      PuttEnd.cup => HintReason.score,
      PuttEnd.water => HintReason.risk,
      PuttEnd.rest => HintReason.generic,
    };
  }

  @override
  Map<String, Object?> view(MinigolfV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  MinigolfV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const MinigolfV2Action.timeout();
    if (json['op'] != 'putt') throw IllegalAction(id, json);
    return MinigolfV2Action.putt(
      Seat.fromId(json['by'] as String),
      json['x'] as int,
      json['y'] as int,
      json['power'] as int,
    );
  }

  @override
  Map<String, Object?> actionToJson(MinigolfV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(MinigolfV2State s) => s.toJson();
}
