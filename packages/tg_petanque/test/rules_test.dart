import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_petanque/tg_petanque.dart';

final rules = PetanqueRules();
final config = petanqueConfigJson(defaultTuning.games.petanque);
final s0 = rules.init(config, 1);
final c = s0.config;

/// A state of round 1 with [balls] on the field around a jack in the centre; [turn] to throw.
PetanqueState at(List<PBall> balls, {Seat turn = Seat.a, int scoreA = 0, int scoreB = 0, int round = 1}) =>
    PetanqueState(
      config: c,
      jack: (x: c.fieldW ~/ 2, y: c.fieldH ~/ 2),
      balls: balls,
      turn: turn,
      starter: Seat.a,
      round: round,
      scoreA: scoreA,
      scoreB: scoreB,
      throws: balls.length,
      lastRound: null,
      over: false,
      winner: null,
      rng: s0.rng,
    );

/// A ball [dx], [dy] from the centre jack.
PBall ball(Seat by, int dx, int dy) => PBall(by, c.fieldW ~/ 2 + dx, c.fieldH ~/ 2 + dy);

/// A throw that barely leaves the thrower's edge (hits nothing near the centre).
PetanqueAction soft(Seat by) => PetanqueAction(by, 0, 1);

void main() {
  test('rules do not import Flutter', () {
    for (final f in ['rules', 'field', 'ai']) {
      expect(File('lib/src/$f.dart').readAsStringSync(), isNot(contains('package:flutter')));
    }
  });

  test('start: the jack near the centre, A throws, nobody has a ball out', () {
    for (var seed = 1; seed < 30; seed++) {
      final s = rules.init(config, seed);
      expect((s.jack.x - c.fieldW ~/ 2).abs(), lessThanOrEqualTo(c.jackJitter));
      expect((s.jack.y - c.fieldH ~/ 2).abs(), lessThanOrEqualTo(c.jackJitter));
      expect(s.turn, Seat.a);
      expect(s.balls, isEmpty);
      expect(s.left(Seat.a), c.ballsPerSide);
      expect(rules.stateToJson(s), rules.stateToJson(rules.init(config, seed)));
    }
  });

  test('a throw by B is the mirror image of the same throw by A', () {
    const far = (x: -1000000, y: -1000000);
    final a = simulateThrow(c, far, const [], Seat.a, 120, 55).balls.last;
    final b = simulateThrow(c, far, const [], Seat.b, 120, 55).balls.last;
    expect((b.x, b.y), (c.fieldW - a.x, c.fieldH - a.y));
    expect(a.y, greaterThan(c.startInset));
  });

  test('legality: the seat to move, angle and power in range; the AI throw is legal at every level', () {
    expect(rules.isLegal(s0, Seat.a, const PetanqueAction(Seat.a, 0, 50)), isTrue);
    expect(rules.isLegal(s0, Seat.b, const PetanqueAction(Seat.b, 0, 50)), isFalse);
    expect(rules.isLegal(s0, Seat.a, PetanqueAction(Seat.a, c.angleMax + 1, 50)), isFalse);
    expect(rules.isLegal(s0, Seat.a, const PetanqueAction(Seat.a, 0, 0)), isFalse);
    expect(() => rules.apply(s0, const PetanqueAction(Seat.b, 0, 50)), throwsA(isA<IllegalAction>()));
    for (var level = 1; level <= 5; level++) {
      final a = rules.aiAction(s0, Seat.a, level, seatAiPrng(1, Seat.a));
      expect(rules.isLegal(s0, Seat.a, a), isTrue);
      expect(rules.legalActions(s0, Seat.a), isNotEmpty);
    }
  });

  test('the side not holding the point throws next; a side out of balls lets the other finish', () {
    // A holds the point: B throws.
    var s = rules.apply(at([ball(Seat.a, 0, -9000)]), soft(Seat.a));
    expect(s.turn, Seat.b);
    // B holds the point but has no balls left: A goes on.
    final bs = [ball(Seat.b, 0, 8000), ball(Seat.b, 20000, 0), ball(Seat.b, -20000, 0)];
    s = rules.apply(at(bs), soft(Seat.a));
    expect(s.turn, Seat.a);
    expect(s.left(Seat.a), 2);
  });

  test('round end: one point per ball closer than the best of the other side, then the winner starts', () {
    final balls = [
      ball(Seat.a, 0, -10000),
      ball(Seat.b, 0, 15000),
      ball(Seat.a, 20000, 0),
      ball(Seat.b, 30000, 30000),
      ball(Seat.a, -12000, 0),
    ];
    final prev = at(balls, turn: Seat.b);
    final next = rules.apply(prev, soft(Seat.b));
    expect(next.scoreA, 2);
    expect(next.scoreB, 0);
    expect(next.round, 2);
    expect(next.turn, Seat.a);
    expect(next.balls, isEmpty);
    expect(next.lastRound!.winner, Seat.a);
    expect(next.lastRound!.points, 2);
    final ev = rules.events(prev, soft(Seat.b), next).map((e) => e.toJson()).toList();
    expect(ev, [
      {
        'type': 'missed',
        'seat': 'b',
        'pieces': [5],
      },
      {
        'type': 'scored',
        'seat': 'a',
        'pieces': [0, 4],
        'detail': 'round',
      },
      {'type': 'turnPassed', 'seat': 'a'},
    ]);
  });

  test('equal best distances: nobody scores and the other side starts the next round', () {
    final balls = [
      ball(Seat.a, 0, -10000),
      ball(Seat.b, 0, 10000),
      ball(Seat.a, 30000, 0),
      ball(Seat.b, -30000, 0),
      ball(Seat.a, 30000, 30000),
    ];
    final next = rules.apply(at(balls, turn: Seat.b), soft(Seat.b));
    expect((next.scoreA, next.scoreB), (0, 0));
    expect(next.lastRound!.winner, isNull);
    expect(next.turn, Seat.b);
    expect(next.starter, Seat.b);
  });

  test('reaching the target ends the game with the field left as it lay; stars by the other side\'s score', () {
    final balls = [
      ball(Seat.a, 0, -6000),
      ball(Seat.b, 0, 30000),
      ball(Seat.a, 0, -14000),
      ball(Seat.b, 30000, 30000),
      ball(Seat.a, -12000, 0),
    ];
    final prev = at(balls, turn: Seat.b, scoreA: 2, scoreB: 2);
    final next = rules.apply(prev, soft(Seat.b));
    expect(next.over, isTrue);
    expect(next.scoreA, 5);
    expect(next.balls.length, 6);
    expect(rules.toMove(next), isNull);
    final r = rules.result(next)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 2);
    expect(rules.events(prev, soft(Seat.b), next).last.toJson(), {'type': 'won', 'seat': 'a'});
  });

  test('timeout: the score decides, equal is a draw', () {
    final d = rules.apply(s0, const PetanqueAction.timeout());
    expect(rules.result(d)!.winner, isNull);
    expect(rules.result(d)!.toJson()['winner'], 'draw');
    final w = rules.apply(at(const [], scoreB: 3), const PetanqueAction.timeout());
    expect(rules.result(w)!.winner, Seat.b);
    expect(rules.result(w)!.stars, 0);
  });

  test('the best AI rolls its first ball right up to the jack, the weakest less close', () {
    var near5 = 0, near1 = 0;
    for (var seed = 1; seed <= 6; seed++) {
      final s = rules.init(config, seed);
      for (final level in [5, 1]) {
        final t = aiThrow(c, s.jack, s.balls, Seat.a, level);
        final o = simulateThrow(c, s.jack, s.balls, Seat.a, t.angle, t.power);
        final d = dist2(o.balls.last, o.jack);
        if (level == 5) {
          near5 += d;
        } else {
          near1 += d;
        }
      }
    }
    expect(near5, lessThan(near1));
  });

  test('a whole game of guides ends with a result and legal throws only', () {
    final ai = {for (final s in Seat.values) s: seatAiPrng(3, s)};
    var s = rules.init(config, 3);
    for (var n = 0; n < 200 && !s.over; n++) {
      final seat = rules.toMove(s)!;
      final a = rules.aiAction(s, seat, 3, ai[seat]!);
      expect(rules.isLegal(s, seat, a), isTrue);
      final next = rules.apply(s, a);
      expect(rules.events(s, a, next), isNotEmpty);
      s = next;
    }
    expect(rules.result(s), isNotNull);
  });
}
