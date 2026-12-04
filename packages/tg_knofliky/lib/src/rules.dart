import 'package:mg_physics/mg_physics.dart' show Body, isqrt, trunc, clampInt;
import 'package:table_api/table_api.dart';

import 'pitch.dart';

/// Cvrnkací fotbal, specs/games/knofliky.md version 1. Pure Dart: no Flutter here (a test checks it).

class KnoflikyState {
  const KnoflikyState({
    required this.config,
    required this.bodies,
    required this.turn,
    required this.goalsA,
    required this.goalsB,
    required this.flicks,
    required this.goal,
    required this.over,
    required this.winner,
  });

  final KnoflikyConfig config;

  /// A's buttons 0–2, B's 3–5, the ball 6 (u, A's frame).
  final List<P> bodies;
  final Seat turn;
  final int goalsA, goalsB, flicks;

  /// Who scored with the last flick: '' nobody, 'a' or 'b'.
  final String goal;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;

  P get ball => bodies[ballIndex];
  List<P> buttonsOf(Seat s) => bodies.sublist(s == Seat.a ? 0 : 3, s == Seat.a ? 3 : 6);
  int goalsOf(Seat s) => s == Seat.a ? goalsA : goalsB;
}

/// Body index of [seat]'s button [piece] (0–2).
int bodyOf(Seat seat, int piece) => (seat == Seat.a ? 0 : 3) + piece;

/// `{by, piece, angle, power}` or `{by: timeout}`.
class KnoflikyAction {
  const KnoflikyAction(Seat this.by, this.piece, this.angle, this.power);
  const KnoflikyAction.timeout() : by = null, piece = 0, angle = 0, power = 0;

  /// Null for timeout.
  final Seat? by;

  /// Own button 0–2; [angle] in tenths of a degree (0 = right, 900 = towards B in A's frame); [power] 1–100.
  final int piece, angle, power;

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'piece': piece, 'angle': angle, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is KnoflikyAction && other.by == by && other.piece == piece && other.angle == angle && other.power == power;

  @override
  int get hashCode => Object.hash(by, piece, angle, power);

  @override
  String toString() => toJson().toString();
}

class KnoflikyResult extends TableResult {
  KnoflikyResult(this.winner, this.scoreA, this.scoreB, this.stars, this.flicks);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB, stars;
  final int flicks;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'flicks': flicks};
}

class KnoflikyRules extends TableRules<KnoflikyState, KnoflikyAction, KnoflikyResult> {
  @override
  String get id => 'knofliky';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  KnoflikyState init(Map<String, Object?> config, int seed) => start(KnoflikyConfig.fromJson(config));

  KnoflikyState start(KnoflikyConfig c) => KnoflikyState(
    config: c,
    bodies: List.unmodifiable(c.kickoff),
    turn: Seat.a,
    goalsA: 0,
    goalsB: 0,
    flicks: 0,
    goal: '',
    over: false,
    winner: null,
  );

  @override
  Seat? toMove(KnoflikyState s) => s.over ? null : s.turn;

  /// Only a sample (contract "Akce", continuous): per button the direction to the ball, then the eight compass
  /// directions, each at every `samplePowers`. [isLegal] decides legality.
  @override
  List<KnoflikyAction> legalActions(KnoflikyState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final b = s.ball;
    return [
      for (var p = 0; p < 3; p++)
        for (final a in [
          angleOf(b.x - s.bodies[bodyOf(seat, p)].x, b.y - s.bodies[bodyOf(seat, p)].y),
          for (var k = 0; k < 8; k++) k * 450,
        ])
          for (final pw in s.config.samplePowers) KnoflikyAction(seat, p, a, pw),
    ];
  }

  @override
  bool isLegal(KnoflikyState s, Seat seat, KnoflikyAction action) =>
      !s.over &&
      action.by == seat &&
      seat == s.turn &&
      action.piece >= 0 &&
      action.piece < 3 &&
      action.angle >= 0 &&
      action.angle < fullTurn &&
      action.power >= 1 &&
      action.power <= 100;

  /// The flick on the bodies of [s] (the UI plays the same steps back).
  FlickOutcome flick(KnoflikyState s, KnoflikyAction a, {void Function(List<Body> bodies)? onStep}) =>
      simulateFlick(s.config, s.bodies, bodyOf(a.by!, a.piece), a.angle, a.power, onStep: onStep);

  @override
  KnoflikyState apply(KnoflikyState s, KnoflikyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _end(s, s.goalsA, s.goalsB, s.bodies, s.flicks, '');
    if (!isLegal(s, a.by!, a)) throw IllegalAction(id, a.toJson());
    final o = flick(s, a);
    final scorer = switch (o.into) {
      'a' => Seat.b,
      'b' => Seat.a,
      _ => null,
    };
    final ga = s.goalsA + (scorer == Seat.a ? 1 : 0), gb = s.goalsB + (scorer == Seat.b ? 1 : 0);
    final bodies = List<P>.unmodifiable(scorer == null ? o.bodies : s.config.kickoff);
    final flicks = s.flicks + 1;
    final goal = scorer?.id ?? '';
    final c = s.config;
    if (ga >= c.goals || gb >= c.goals || flicks >= c.maxFlicks) return _end(s, ga, gb, bodies, flicks, goal);
    return KnoflikyState(
      config: c,
      bodies: bodies,
      turn: scorer == null ? s.turn.other : scorer.other,
      goalsA: ga,
      goalsB: gb,
      flicks: flicks,
      goal: goal,
      over: false,
      winner: null,
    );
  }

  KnoflikyState _end(KnoflikyState s, int ga, int gb, List<P> bodies, int flicks, String goal) => KnoflikyState(
    config: s.config,
    bodies: bodies,
    turn: s.turn,
    goalsA: ga,
    goalsB: gb,
    flicks: flicks,
    goal: goal,
    over: true,
    winner: ga > gb
        ? Seat.a
        : gb > ga
        ? Seat.b
        : null,
  );

  @override
  KnoflikyResult? result(KnoflikyState s) {
    if (!s.over) return null;
    final d = s.goalsA - s.goalsB, sm = s.config.starMargins;
    final stars = d <= 0
        ? 0
        : d >= sm[0]
        ? 3
        : d >= sm[1]
        ? 2
        : 1;
    return KnoflikyResult(s.winner, s.goalsA, s.goalsB, stars, s.flicks);
  }

  /// Centre of the goal [seat] attacks (the far one) and of the goal it defends.
  static P attackGoal(KnoflikyConfig c, Seat seat) => P(c.mid, seat == Seat.a ? c.h : 0);
  static P ownGoal(KnoflikyConfig c, Seat seat) => P(c.mid, seat == Seat.a ? 0 : c.h);

  static int _dist(P a, P b) => isqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));

  /// Value of a flick outcome for [seat] (spec "AI").
  static int value(KnoflikyConfig c, Seat seat, FlickOutcome o) {
    if (o.into != '') return o.into == (seat == Seat.a ? 'b' : 'a') ? 1000000000 : -1000000000;
    final ball = o.bodies[ballIndex];
    return -_dist(ball, attackGoal(c, seat)) + clampInt(_dist(ball, ownGoal(c, seat)), 0, c.h ~/ 2);
  }

  /// The candidate flicks of the spec in order: for kind (ghost ball, straight at the ball), for power, for button.
  static List<KnoflikyAction> candidates(KnoflikyState s, Seat seat) {
    final c = s.config, b = s.ball, g = attackGoal(c, seat);
    final rr = c.ballR + c.buttonR;
    final gx = b.x - g.x, gy = b.y - g.y;
    final l = isqrt(gx * gx + gy * gy);
    final ghost = l == 0 ? b : P(b.x + trunc(gx * rr, l), b.y + trunc(gy * rr, l));
    return [
      for (final t in [ghost, b])
        for (final pw in c.aiPowers)
          for (var p = 0; p < 3; p++)
            KnoflikyAction(seat, p, angleOf(t.x - s.bodies[bodyOf(seat, p)].x, t.y - s.bodies[bodyOf(seat, p)].y), pw),
    ];
  }

  @override
  KnoflikyAction aiAction(KnoflikyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final c = s.config;
    final budget = c.aiBudget[level - 1];
    final fixed = candidates(s, seat);
    final list = [
      ...fixed.take(budget),
      for (var k = fixed.length; k < budget; k++)
        KnoflikyAction(seat, ai.nextInt(3), ai.nextInt(fullTurn), 20 + ai.nextInt(81)),
    ];
    var best = list.first;
    int? bestV;
    for (final a in list) {
      final v = value(c, seat, flick(s, a));
      if (bestV == null || v > bestV) {
        bestV = v;
        best = a;
      }
    }
    final sa = c.aiScatter[level - 1], sp = c.aiPowerScatter[level - 1];
    final angle = (best.angle + ai.nextInt(2 * sa + 1) - sa) % fullTurn;
    final power = clampInt(best.power + ai.nextInt(2 * sp + 1) - sp, 1, 100);
    return KnoflikyAction(seat, best.piece, angle, power);
  }

  @override
  List<GameEvent> events(KnoflikyState prev, KnoflikyAction a, KnoflikyState next) {
    final out = <GameEvent>[];
    if (a.by != null) {
      final by = a.by!;
      out.add(GameEvent(GameEventType.moved, seat: by, pieces: [bodyOf(by, a.piece)]));
      if (next.goal != '') {
        final scorer = Seat.fromId(next.goal);
        out.add(
          GameEvent(GameEventType.scored, seat: scorer, pieces: const [ballIndex], detail: scorer == by ? '' : 'own'),
        );
        if (!next.over && next.goalsOf(scorer) == next.config.goals - 1) {
          out.add(GameEvent(GameEventType.nearWin, seat: scorer));
        }
      } else if (next.ball == prev.ball) {
        out.add(GameEvent(GameEventType.missed, seat: by, pieces: [bodyOf(by, a.piece)]));
      }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    } else if (a.by != null && next.turn != a.by) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Plays the flick on a copy: own goal = score, ball near the far goal = threat, ball away from the own goal
  /// out of the own half = safe, else generic.
  @override
  HintReason explain(KnoflikyState s, KnoflikyAction a) {
    if (a.by == null || !isLegal(s, a.by!, a)) return HintReason.generic;
    final c = s.config, seat = a.by!;
    final o = flick(s, a);
    if (o.into != '') return value(c, seat, o) > 0 ? HintReason.score : HintReason.generic;
    final ball = o.bodies[ballIndex];
    if (_dist(ball, attackGoal(c, seat)) < c.h ~/ 3) return HintReason.threat;
    if (_dist(s.ball, ownGoal(c, seat)) < c.h ~/ 2 && _dist(ball, ownGoal(c, seat)) >= c.h ~/ 2) {
      return HintReason.safe;
    }
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(KnoflikyState s, Seat? seat) => stateToJson(s);

  @override
  KnoflikyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KnoflikyAction.timeout();
    return KnoflikyAction(
      Seat.fromId(json['by'] as String),
      json['piece'] as int,
      json['angle'] as int,
      json['power'] as int,
    );
  }

  @override
  Map<String, Object?> actionToJson(KnoflikyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KnoflikyState s) => {
    'a': [for (final p in s.buttonsOf(Seat.a)) p.toJson()],
    'b': [for (final p in s.buttonsOf(Seat.b)) p.toJson()],
    'ball': s.ball.toJson(),
    'turn': s.turn.id,
    'goals': {'a': s.goalsA, 'b': s.goalsB},
    'flicks': s.flicks,
    'goal': s.goal,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
  };
}
