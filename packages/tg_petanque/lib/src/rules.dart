import 'package:mg_physics/mg_physics.dart' show clampInt;
import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'field.dart';

/// Pétanque, specs/games/petanque.md version 2. Pure Dart: no Flutter here (a test checks it).
/// Rules count in seat A's frame: x right, y up, A throws from y = 0, B from y = fieldH.

/// A finished round as it lay on the field when the last ball stopped.
class PetanqueRound {
  const PetanqueRound({required this.winner, required this.points, required this.jack, required this.balls});

  /// Null when both sides were just as close (nobody scores).
  final Seat? winner;
  final int points;
  final Pt jack;
  final List<PBall> balls;

  Map<String, Object?> toJson() => {
    'winner': winner?.id ?? '',
    'points': points,
    'jack': ptJson(jack),
    'balls': [for (final b in balls) b.toJson()],
  };
}

class PetanqueState {
  const PetanqueState({
    required this.config,
    required this.jack,
    required this.balls,
    required this.turn,
    required this.starter,
    required this.round,
    required this.scoreA,
    required this.scoreB,
    required this.throws,
    required this.lastRound,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final PetanqueConfig config;
  final Pt jack;

  /// The balls of this round in throw order.
  final List<PBall> balls;
  final Seat turn, starter;

  /// 1-based.
  final int round;
  final int scoreA, scoreB;

  /// Throws in the whole game.
  final int throws;

  /// The round that ended last; null in round 1.
  final PetanqueRound? lastRound;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int score(Seat s) => s == Seat.a ? scoreA : scoreB;

  /// Balls [s] still holds in this round.
  int left(Seat s) => config.ballsPerSide - balls.where((b) => b.by == s).length;

  Map<String, Object?> toJson() => {
    'jack': ptJson(jack),
    'balls': [for (final b in balls) b.toJson()],
    'turn': turn.id,
    'starter': starter.id,
    'round': round,
    'score': {'a': scoreA, 'b': scoreB},
    'throws': throws,
    if (lastRound != null) 'lastRound': lastRound!.toJson(),
    'over': over,
    'winner': over ? (winner?.id ?? 'draw') : '',
    'rng': rng,
  };
}

/// `{by, angle, power}` (angle = sideways per 1000 forward in the thrower's frame, power 1–100) or `{by: timeout}`.
class PetanqueAction {
  const PetanqueAction(Seat this.by, this.angle, this.power);
  const PetanqueAction.timeout() : by = null, angle = 0, power = 0;

  /// Null for timeout.
  final Seat? by;
  final int angle, power;

  bool get isThrow => by != null;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'angle': angle, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is PetanqueAction && other.by == by && other.angle == angle && other.power == power;

  @override
  int get hashCode => Object.hash(by, angle, power);

  @override
  String toString() => toJson().toString();
}

class PetanqueResult extends TableResult {
  PetanqueResult(this.winner, this.scoreA, this.scoreB, this.stars, this.rounds);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB, stars;
  final int rounds;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rounds': rounds};
}

/// The jack of a new round: up to `jackJitter` from the centre on each axis, x first.
Pt placeJack(PetanqueConfig c, Prng r) {
  final j = c.jackJitter;
  final x = c.fieldW ~/ 2 + r.nextInt(2 * j + 1) - j;
  final y = c.fieldH ~/ 2 + r.nextInt(2 * j + 1) - j;
  return (x: x, y: y);
}

/// Who throws next in a running round (spec "Průběh" 3).
Seat nextThrower(PetanqueConfig c, List<PBall> balls, Pt jack, Seat last) {
  int left(Seat s) => c.ballsPerSide - balls.where((b) => b.by == s).length;
  if (left(Seat.a) == 0) return Seat.b;
  if (left(Seat.b) == 0) return Seat.a;
  final h = holder(c, balls, jack);
  return h == null ? last.other : h.other;
}

class PetanqueRules extends TableRules<PetanqueState, PetanqueAction, PetanqueResult> {
  @override
  String get id => 'petanque';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  PetanqueState init(Map<String, Object?> config, int seed) {
    final c = PetanqueConfig.fromJson(config);
    final r = Prng(seed);
    final jack = placeJack(c, r);
    return PetanqueState(
      config: c,
      jack: jack,
      balls: const [],
      turn: Seat.a,
      starter: Seat.a,
      round: 1,
      scoreA: 0,
      scoreB: 0,
      throws: 0,
      lastRound: null,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(PetanqueState s) => s.over ? null : s.turn;

  /// Only a sample (contract "Akce", continuous): every `sampleAngles` with every `samplePowers`.
  @override
  List<PetanqueAction> legalActions(PetanqueState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config;
    return [
      for (final a in c.sampleAngles)
        for (final p in c.samplePowers) PetanqueAction(seat, a, p),
    ];
  }

  @override
  bool isLegal(PetanqueState s, Seat seat, PetanqueAction action) =>
      !s.over &&
      action.isThrow &&
      action.by == seat &&
      seat == s.turn &&
      action.angle.abs() <= s.config.angleMax &&
      action.power >= 1 &&
      action.power <= 100;

  @override
  PetanqueState apply(PetanqueState s, PetanqueAction action) {
    if (s.over) throw IllegalAction(id, action.toJson());
    if (!action.isThrow) return _finish(s, s.scoreA, s.scoreB, s.jack, s.balls, s.lastRound);
    final by = action.by!;
    if (!isLegal(s, by, action)) throw IllegalAction(id, action.toJson());
    final c = s.config;
    final out = simulateThrow(c, s.jack, s.balls, by, action.angle, action.power);
    final throws = s.throws + 1;
    if (out.balls.length < 2 * c.ballsPerSide) {
      return PetanqueState(
        config: c,
        jack: out.jack,
        balls: List.unmodifiable(out.balls),
        turn: nextThrower(c, out.balls, out.jack, by),
        starter: s.starter,
        round: s.round,
        scoreA: s.scoreA,
        scoreB: s.scoreB,
        throws: throws,
        lastRound: s.lastRound,
        over: false,
        winner: null,
        rng: s.rng,
      );
    }
    // The round ends: the holder scores one point per ball closer than the other side's best.
    final w = holder(c, out.balls, out.jack);
    final pts = pointBalls(c, out.balls, out.jack).length;
    final round = PetanqueRound(winner: w, points: pts, jack: out.jack, balls: List.unmodifiable(out.balls));
    final a = s.scoreA + (w == Seat.a ? pts : 0), b = s.scoreB + (w == Seat.b ? pts : 0);
    if (a >= c.target || b >= c.target || s.round >= c.maxRounds) {
      return _finish(s, a, b, out.jack, round.balls, round, throws: throws);
    }
    final r = Prng(s.rng);
    final jack = placeJack(c, r);
    final starter = w ?? s.starter.other;
    return PetanqueState(
      config: c,
      jack: jack,
      balls: const [],
      turn: starter,
      starter: starter,
      round: s.round + 1,
      scoreA: a,
      scoreB: b,
      throws: throws,
      lastRound: round,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  /// The game ends with the field as it lies; the higher score wins.
  PetanqueState _finish(
    PetanqueState s,
    int a,
    int b,
    Pt jack,
    List<PBall> balls,
    PetanqueRound? last, {
    int? throws,
  }) => PetanqueState(
    config: s.config,
    jack: jack,
    balls: balls,
    turn: s.turn,
    starter: s.starter,
    round: s.round,
    scoreA: a,
    scoreB: b,
    throws: throws ?? s.throws,
    lastRound: last,
    over: true,
    winner: a > b
        ? Seat.a
        : b > a
        ? Seat.b
        : null,
    rng: s.rng,
  );

  @override
  PetanqueAction aiAction(PetanqueState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final t = aiThrow(s.config, s.jack, s.balls, seat, level);
    final c = s.config;
    final sa = c.aiAngleScatter[level - 1], sp = c.aiPowerScatter[level - 1];
    final ea = ai.nextInt(2 * sa + 1) - sa;
    final ep = ai.nextInt(2 * sp + 1) - sp;
    return PetanqueAction(seat, clampInt(t.angle + ea, -c.angleMax, c.angleMax), clampInt(t.power + ep, 1, 100));
  }

  @override
  PetanqueResult? result(PetanqueState s) {
    if (!s.over) return null;
    final so = s.config.starOpp;
    final stars = s.winner != Seat.a ? 0 : (s.scoreB <= so[0] ? 3 : (s.scoreB <= so[1] ? 2 : 1));
    return PetanqueResult(s.winner, s.scoreA, s.scoreB, stars, s.round);
  }

  /// The field right after the throw that led from [prev] to [next] (the finished round when it ended).
  static ({Pt jack, List<PBall> balls}) afterThrow(PetanqueState prev, PetanqueState next) =>
      next.lastRound != prev.lastRound
      ? (jack: next.lastRound!.jack, balls: next.lastRound!.balls)
      : (jack: next.jack, balls: next.balls);

  @override
  List<GameEvent> events(PetanqueState prev, PetanqueAction action, PetanqueState next) {
    final out = <GameEvent>[];
    if (action.isThrow) {
      final by = action.by!;
      final f = afterThrow(prev, next);
      final i = f.balls.length - 1;
      out.add(
        holder(prev.config, f.balls, f.jack) == by
            ? GameEvent(GameEventType.moved, seat: by, pieces: [i], detail: 'point')
            : GameEvent(GameEventType.missed, seat: by, pieces: [i]),
      );
      final ended = next.lastRound != prev.lastRound;
      final w = next.lastRound?.winner;
      if (ended && w != null) {
        out.add(GameEvent(GameEventType.scored, seat: w, pieces: pointBalls(prev.config, f.balls, f.jack), detail: 'round'));
        final need = next.config.target - 1;
        if (!next.over && prev.score(w) < need && next.score(w) >= need) {
          out.add(GameEvent(GameEventType.nearWin, seat: w));
        }
      }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    } else if (action.isThrow && next.turn != action.by) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Plays the throw on a copy: a won game or holding the point = score, else generic.
  @override
  HintReason explain(PetanqueState s, PetanqueAction action) {
    final by = action.by;
    if (by == null || !isLegal(s, by, action)) return HintReason.generic;
    final next = apply(s, action);
    if (next.over) return next.winner == by ? HintReason.score : HintReason.generic;
    final f = afterThrow(s, next);
    return holder(s.config, f.balls, f.jack) == by ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(PetanqueState s, Seat? seat) => s.toJson();

  @override
  PetanqueAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PetanqueAction.timeout();
    return PetanqueAction(Seat.fromId(json['by'] as String), json['angle'] as int, json['power'] as int);
  }

  @override
  Map<String, Object?> actionToJson(PetanqueAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PetanqueState s) => s.toJson();
}
