import 'package:mg_physics/mg_physics.dart' show Body;
import 'package:table_api/table_api.dart';

import 'config.dart';
import 'throw.dart';

/// Plechovky, specs/games/plechovky.md version 2: every turn the thrower gets a fresh pyramid of six cans and three
/// balls; cans knocked down score, all six with fewer balls earn a bonus. Pure Dart: no Flutter here (a test checks
/// it).

/// How the last ball ended: [by] threw it, [down] = cans it brought down, [ball] `rest` | `out` (empty before the
/// first ball), [points] = the points of the turn it ended, −1 when the turn goes on.
class PlechovkyLast {
  const PlechovkyLast({this.by, this.down = const [], this.ball = '', this.points = -1, this.cleared = false});

  final Seat? by;
  final List<int> down;
  final String ball;
  final int points;

  /// The ball brought the last standing can down.
  final bool cleared;

  Map<String, Object?> toJson() => {
    'by': by?.id ?? '',
    'down': down,
    'ball': ball,
    'points': points,
    'cleared': cleared,
  };
}

class PlechovkyState {
  const PlechovkyState({
    required this.config,
    required this.round,
    required this.turn,
    required this.balls,
    required this.cans,
    required this.scoresA,
    required this.scoresB,
    required this.last,
    required this.over,
  });

  final PlechovkyConfig config;

  /// 1…rounds; A throws first in every round.
  final int round;
  final Seat turn;

  /// Balls the seat to move has thrown in this turn.
  final int balls;
  final List<Can> cans;

  /// Points of every finished turn of a seat.
  final List<int> scoresA, scoresB;
  final PlechovkyLast last;
  final bool over;

  List<int> scores(Seat s) => s == Seat.a ? scoresA : scoresB;
  int total(Seat s) => scores(s).fold(0, (a, b) => a + b);
  int get standing => cans.where((c) => c.up).length;

  Map<String, Object?> toJson() => {
    'round': round,
    'turn': turn.id,
    'balls': balls,
    'cans': [for (final c in cans) c.toJson()],
    'scores': {'a': scoresA, 'b': scoresB},
    'last': last.toJson(),
    'over': over,
  };
}

/// `{by: a|b, x, angle, power}`: release point on the thrower's line (u), degrees from straight ahead (+ right),
/// power 1–100. Or `{by: timeout}`.
class PlechovkyAction {
  const PlechovkyAction(Seat this.by, this.x, this.angle, this.power);
  const PlechovkyAction.timeout() : by = null, x = 0, angle = 0, power = 0;

  final Seat? by;
  final int x, angle, power;

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'x': x, 'angle': angle, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is PlechovkyAction && other.by == by && other.x == x && other.angle == angle && other.power == power;

  @override
  int get hashCode => Object.hash(by, x, angle, power);

  @override
  String toString() => toJson().toString();
}

class PlechovkyResult extends TableResult {
  PlechovkyResult(this.s);

  final PlechovkyState s;

  /// Turns both seats finished; after a timeout only those count.
  int get _common => s.scoresA.length < s.scoresB.length ? s.scoresA.length : s.scoresB.length;
  int _sum(List<int> l) => l.take(_common).fold(0, (a, b) => a + b);

  @override
  int get scoreA => _sum(s.scoresA);
  @override
  int get scoreB => _sum(s.scoresB);

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  /// Only after a win of seat A: `starPoints[0]` points 3★, `starPoints[1]` 2★, otherwise 1★.
  @override
  int get stars {
    if (winner != Seat.a) return 0;
    final sp = s.config.starPoints;
    return scoreA >= sp[0] ? 3 : (scoreA >= sp[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'scores': {'a': s.scoresA, 'b': s.scoresB},
  };
}

class PlechovkyRules extends TableRules<PlechovkyState, PlechovkyAction, PlechovkyResult> {
  @override
  String get id => 'plechovky';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  PlechovkyState init(Map<String, Object?> config, int seed) => start(PlechovkyConfig.fromJson(config));

  /// No randomness in the rules: the seed only feeds the AI streams.
  PlechovkyState start(PlechovkyConfig c) => PlechovkyState(
    config: c,
    round: 1,
    turn: Seat.a,
    balls: 0,
    cans: freshPyramid(c),
    scoresA: const [],
    scoresB: const [],
    last: const PlechovkyLast(),
    over: false,
  );

  @override
  Seat? toMove(PlechovkyState s) => s.over ? null : s.turn;

  @override
  bool isLegal(PlechovkyState s, Seat seat, PlechovkyAction action) {
    final c = s.config;
    return !s.over &&
        action.by == seat &&
        seat == s.turn &&
        action.x >= c.laneX[0] &&
        action.x <= c.laneX[1] &&
        action.angle.abs() <= c.maxAngle &&
        action.power >= 1 &&
        action.power <= 100;
  }

  /// A sample for the soak: every `sampleX` × `sampleAngles` × `samplePowers` in this order.
  @override
  List<PlechovkyAction> legalActions(PlechovkyState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config;
    return [
      for (final x in c.sampleX)
        for (final d in c.sampleAngles)
          for (final p in c.samplePowers) PlechovkyAction(seat, x, d, p),
    ];
  }

  /// The ball's simulation for the UI: [onStep] sees ball and cans after every step.
  ThrowOut simulate(PlechovkyState s, PlechovkyAction a, {void Function(List<Body> bodies)? onStep}) =>
      simulateThrow(s.config, s.cans, a.x, a.angle, a.power, ballR: s.config.ballROf(a.by!), onStep: onStep);

  @override
  PlechovkyState apply(PlechovkyState s, PlechovkyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _copy(s, over: true, last: const PlechovkyLast());
    if (!isLegal(s, a.by!, a)) throw IllegalAction(id, a.toJson());
    final c = s.config;
    final seat = a.by!;
    final out = simulate(s, a);
    final balls = s.balls + 1;
    final standing = out.cans.where((k) => k.up).length;
    final cleared = standing == 0;
    final last = PlechovkyLast(by: seat, down: out.down, ball: out.out ? 'out' : 'rest', cleared: cleared);
    if (!cleared && balls < c.balls) return _copy(s, balls: balls, cans: out.cans, last: last);
    // The turn ends: knocked cans, plus the bonus for clearing with fewer balls.
    final points = 6 - standing + (cleared ? c.clearBonus[balls - 1] : 0);
    final ended = PlechovkyLast(by: seat, down: out.down, ball: last.ball, points: points, cleared: cleared);
    final scoresA = seat == Seat.a ? List<int>.unmodifiable([...s.scoresA, points]) : s.scoresA;
    final scoresB = seat == Seat.b ? List<int>.unmodifiable([...s.scoresB, points]) : s.scoresB;
    final over = seat == Seat.b && s.round >= c.rounds;
    return PlechovkyState(
      config: c,
      round: seat == Seat.b && !over ? s.round + 1 : s.round,
      turn: over ? seat : seat.other,
      balls: 0,
      cans: over ? out.cans : freshPyramid(c),
      scoresA: scoresA,
      scoresB: scoresB,
      last: ended,
      over: over,
    );
  }

  PlechovkyState _copy(PlechovkyState s, {int? balls, List<Can>? cans, PlechovkyLast? last, bool? over}) =>
      PlechovkyState(
        config: s.config,
        round: s.round,
        turn: s.turn,
        balls: balls ?? s.balls,
        cans: cans ?? s.cans,
        scoresA: s.scoresA,
        scoresB: s.scoresB,
        last: last ?? s.last,
        over: over ?? s.over,
      );

  /// specs "AI": `aiTries[L−1]` throws aimed at the base with the level's scatter; the one that brings most cans
  /// down is thrown (first on a tie). Random draws per try: x, angle, power.
  @override
  PlechovkyAction aiAction(PlechovkyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final c = s.config;
    final l = level.clamp(1, 5) - 1;
    final t = aimTarget(c, s.cans);
    int jitter(int k) => ai.nextInt(2 * k + 1) - k;
    PlechovkyAction? best;
    var bestDown = -1;
    for (var i = 0; i < c.aiTries[l]; i++) {
      // The aim point slips sideways by the x scatter; the thrower stands in front of it.
      final aim = (x: t.x + jitter(c.aiXScatter[l]), y: t.y);
      final x = aim.x.clamp(c.laneX[0], c.laneX[1]);
      final angle = (angleTo(c, x, aim) + jitter(c.aiAngleScatter[l])).clamp(-c.maxAngle, c.maxAngle);
      final power = (c.aiPower[l] + jitter(c.aiPowerScatter[l])).clamp(1, 100);
      final a = PlechovkyAction(seat, x, angle, power);
      final down = c.aiTries[l] == 1 ? 0 : simulate(s, a).down.length;
      if (down > bestDown) {
        best = a;
        bestDown = down;
      }
    }
    return best!;
  }

  @override
  PlechovkyResult? result(PlechovkyState s) => s.over ? PlechovkyResult(s) : null;

  @override
  List<GameEvent> events(PlechovkyState prev, PlechovkyAction a, PlechovkyState next) {
    final out = <GameEvent>[];
    final seat = a.by;
    if (seat != null) {
      final l = next.last;
      out.add(
        l.down.isEmpty
            ? GameEvent(GameEventType.missed, seat: seat, detail: l.ball)
            : GameEvent(GameEventType.scored, seat: seat, pieces: l.down, detail: l.cleared ? 'clear' : ''),
      );
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// `score` when the throw (as given) brings a can down, otherwise `generic`.
  @override
  HintReason explain(PlechovkyState s, PlechovkyAction a) {
    if (a.by == null || !isLegal(s, a.by!, a)) return HintReason.generic;
    return simulate(s, a).down.isEmpty ? HintReason.generic : HintReason.score;
  }

  @override
  Map<String, Object?> view(PlechovkyState s, Seat? seat) => s.toJson();

  @override
  PlechovkyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PlechovkyAction.timeout();
    return PlechovkyAction(
      Seat.fromId(json['by'] as String),
      json['x'] as int,
      json['angle'] as int,
      json['power'] as int,
    );
  }

  @override
  Map<String, Object?> actionToJson(PlechovkyAction a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(PlechovkyState s) => s.toJson();
}
