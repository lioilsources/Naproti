import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_knofliky/tg_knofliky.dart';

final rules = KnoflikyRules();
final config = knoflikyConfigJson(defaultTuning.games.knofliky);
final c = KnoflikyConfig.fromJson(config);

/// A state with the given bodies (A 0–2, B 3–5, ball 6); [turn] to move.
KnoflikyState at(List<P> bodies, {Seat turn = Seat.a, int goalsA = 0, int goalsB = 0, int flicks = 0}) => KnoflikyState(
  config: c,
  bodies: bodies,
  turn: turn,
  goalsA: goalsA,
  goalsB: goalsB,
  flicks: flicks,
  goal: '',
  over: false,
  winner: null,
);

/// A's button 0 right below a ball near B's goal; B's buttons out of the way at the left.
List<P> nearGoalB() => [
  P(c.mid, c.h - 16000),
  const P(10000, 20000),
  const P(50000, 20000),
  const P(5000, 60000),
  const P(5000, 70000),
  const P(5000, 80000),
  P(c.mid, c.h - 8000),
];

void main() {
  test('rules.dart and pitch.dart do not import Flutter', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/pitch.dart']) {
      expect(File(f).readAsStringSync(), isNot(contains('package:flutter')), reason: f);
    }
  });

  test('kickoff: A at the bottom, B turned 180°, ball in the centre, A starts', () {
    final s = rules.init(config, 1);
    expect(s.turn, Seat.a);
    expect(s.ball, P(c.w ~/ 2, c.h ~/ 2));
    for (var i = 0; i < 3; i++) {
      final a = s.bodies[i], b = s.bodies[3 + i];
      expect(a.y, lessThan(c.h ~/ 2));
      expect(P(c.w - a.x, c.h - a.y), b);
    }
  });

  test('integer angles: compass points, table and angleOf round trip', () {
    expect(
      [
        for (final a in [0, 900, 1800, 2700]) sin10k(a),
      ],
      [0, 10000, 0, -10000],
    );
    expect(
      [
        for (final a in [0, 900, 1800, 2700]) cos10k(a),
      ],
      [10000, 0, -10000, 0],
    );
    expect(sin10k(300), 5000);
    expect(sin10k(455), (7071 + 7193) ~/ 2);
    expect(angleOf(0, 0), 0);
    for (final a in [0, 1, 123, 450, 899, 900, 1350, 1801, 2250, 2700, 3150, 3599]) {
      expect((angleOf(cos10k(a), sin10k(a)) - a).abs() % 3599, lessThanOrEqualTo(1), reason: '$a');
    }
  });

  test('only the seat to move flicks, with its own button and a sane angle and power', () {
    final s = rules.init(config, 1);
    expect(rules.isLegal(s, Seat.a, const KnoflikyAction(Seat.a, 2, 3599, 100)), isTrue);
    expect(rules.isLegal(s, Seat.b, const KnoflikyAction(Seat.b, 0, 900, 50)), isFalse);
    expect(rules.isLegal(s, Seat.a, const KnoflikyAction(Seat.a, 3, 900, 50)), isFalse);
    expect(rules.isLegal(s, Seat.a, const KnoflikyAction(Seat.a, 0, 3600, 50)), isFalse);
    expect(rules.isLegal(s, Seat.a, const KnoflikyAction(Seat.a, 0, 900, 0)), isFalse);
    expect(() => rules.apply(s, const KnoflikyAction(Seat.b, 0, 900, 50)), throwsA(isA<IllegalAction>()));
    final sample = rules.legalActions(s, Seat.a);
    expect(sample, hasLength(3 * 9 * c.samplePowers.length));
    expect(sample.every((a) => rules.isLegal(s, Seat.a, a)), isTrue);
    expect(rules.legalActions(s, Seat.b), isEmpty);
  });

  test('a flick that misses the ball: missed, the turn passes, bodies stay on the pitch', () {
    final s = rules.init(config, 1);
    const a = KnoflikyAction(Seat.a, 1, 1800, 40);
    final next = rules.apply(s, a);
    expect(next.ball, s.ball);
    expect(next.bodies[1].x, lessThan(s.bodies[1].x));
    expect(next.bodies[1].x, greaterThanOrEqualTo(0));
    expect(next.turn, Seat.b);
    expect(next.flicks, 1);
    expect(rules.events(s, a, next).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.missed,
      GameEventType.turnPassed,
    ]);
  });

  test('a goal: kickoff again, the conceding seat starts; the third goal wins', () {
    const a = KnoflikyAction(Seat.a, 0, 900, 100);
    final s = at(nearGoalB());
    final next = rules.apply(s, a);
    expect(next.goal, 'a');
    expect(next.goalsA, 1);
    expect(next.bodies, c.kickoff);
    expect(next.turn, Seat.b);
    expect(rules.events(s, a, next).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.scored,
      GameEventType.turnPassed,
    ]);
    final two = rules.apply(at(nearGoalB(), goalsA: 1), a);
    expect(rules.events(at(nearGoalB(), goalsA: 1), a, two).map((e) => e.type), contains(GameEventType.nearWin));
    final end = rules.apply(at(nearGoalB(), goalsA: 2, goalsB: 1), a);
    expect(end.over, isTrue);
    expect(end.winner, Seat.a);
    final r = rules.result(end)!;
    expect([r.scoreA, r.scoreB, r.stars], [3, 1, 2]);
    expect(rules.events(at(nearGoalB()), a, end).last.type, GameEventType.won);
  });

  test('an own goal counts for the other seat, and the scorer of it flicks again', () {
    // B's button 3 below the ball near B's own goal, flicking towards B's goal line.
    final b = nearGoalB();
    final bodies = [b[1], b[2], const P(55000, 10000), b[0], b[3], b[4], b[6]];
    const a = KnoflikyAction(Seat.b, 0, 900, 100);
    final s = at(bodies, turn: Seat.b);
    final next = rules.apply(s, a);
    expect(next.goal, 'a');
    expect(next.turn, Seat.b);
    final ev = rules.events(s, a, next);
    expect(ev[1].detail, 'own');
    expect(ev[1].seat, Seat.a);
    expect(ev.map((e) => e.type), isNot(contains(GameEventType.turnPassed)));
  });

  test('timeout and the flick cap end the game on goals', () {
    final s = at(rules.init(config, 1).bodies, goalsB: 1);
    final t = rules.apply(s, const KnoflikyAction.timeout());
    expect(t.over, isTrue);
    expect(t.winner, Seat.b);
    final capped = rules.apply(at(s.bodies, flicks: c.maxFlicks - 1), const KnoflikyAction(Seat.a, 1, 1800, 30));
    expect(capped.over, isTrue);
    expect(rules.result(capped)!.winner, isNull);
  });

  test('AI: legal, decided by its own stream only, strong levels score from close range', () {
    final s = rules.init(config, 1);
    for (var level = 1; level <= 5; level++) {
      final a1 = rules.aiAction(s, Seat.a, level, seatAiPrng(3, Seat.a));
      final a2 = rules.aiAction(s, Seat.a, level, seatAiPrng(3, Seat.a));
      expect(a1, a2);
      expect(rules.isLegal(s, Seat.a, a1), isTrue);
    }
    final close = at(nearGoalB());
    final a = rules.aiAction(close, Seat.a, 5, seatAiPrng(1, Seat.a));
    expect(rules.apply(close, a).goal, 'a');
    expect(rules.explain(close, a), HintReason.score);
  });

  test('AI against AI ends within the flick cap with every body on the pitch', () {
    for (var seed = 1; seed <= 3; seed++) {
      final ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
      var s = rules.init(config, seed);
      while (rules.result(s) == null) {
        final a = rules.aiAction(s, s.turn, 1 + seed, ai[s.turn]!);
        s = rules.apply(s, a);
        for (final p in s.bodies) {
          expect(p.x >= 0 && p.x <= c.w && p.y >= -c.goalDepth && p.y <= c.h + c.goalDepth, isTrue, reason: '$p');
        }
      }
      expect(s.flicks, lessThanOrEqualTo(c.maxFlicks));
    }
  });
}
