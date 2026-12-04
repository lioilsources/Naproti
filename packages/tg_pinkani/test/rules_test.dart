import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_pinkani/tg_pinkani.dart';

final rules = PinkaniRules();

/// A running rally: the ball at ([x], [y]) with velocity ([vx], [vy]); paddles at [ax], [bx].
PinkaniState rally(int x, int y, int vx, int vy, {int ax = 3000, int bx = 3000, int speed = 70, int hits = 0}) {
  final s0 = rules.init(const {}, 1);
  return PinkaniState(
    config: s0.config,
    tick: 0,
    ball: PinkaniBall(x, y, vx, vy),
    a: PinkaniPaddle(ax, ax),
    b: PinkaniPaddle(bx, bx),
    scoreA: 0,
    scoreB: 0,
    speed: speed,
    hits: hits,
    serves: 0,
    pause: 0,
    over: false,
    rng: s0.rng,
  );
}

PinkaniState ticks(PinkaniState s, int n) => rules.apply(s, PinkaniAction.tick(n));

void main() {
  test('start: ball resting in the middle, the first serve flies to seat A', () {
    final s = rules.init(const {}, 7);
    expect(s.ball.vx, 0);
    expect(s.ball.vy, 0);
    expect(s.pause, s.config.pointPause);
    final served = ticks(s, s.config.pointPause);
    expect(served.ball.vy, lessThan(0));
    final v = served.ball;
    expect(v.vx.abs() * 1000, lessThanOrEqualTo(s.config.speedStart * s.config.serveBend));
    // Same seed, same serve.
    expect(rules.stateToJson(ticks(rules.init(const {}, 7), 60)), rules.stateToJson(served));
  });

  test('paddle follows its target along its edge at its speed, clipped to the field', () {
    var s = rules.apply(rally(3000, 5000, 0, 1), const PinkaniAction.move(Seat.a, 99999));
    expect(s.a.tx, s.config.w - s.config.paddleHalf);
    s = ticks(s, 1);
    expect(s.a.x, 3000 + s.config.speedA);
    s = rules.apply(s, const PinkaniAction.move(Seat.b, -5));
    expect(s.b.tx, s.config.paddleHalf);
  });

  test('a centre hit sends the ball straight back faster, a tip hit bends it', () {
    final c = rules.init(const {}, 1).config;
    final line = c.lineOf(Seat.a);
    final straight = ticks(rally(3000, line + 30, 0, -70), 1);
    expect(straight.hits, 1);
    expect(straight.speed, 70 + c.speedStep);
    expect(straight.ball.vx, 0);
    expect(straight.ball.vy, 70 + c.speedStep);
    final tip = ticks(rally(3000 + c.paddleHalf, line + 30, 0, -70), 1);
    expect(tip.ball.vx, greaterThan(0));
    expect(tip.ball.vy, greaterThan(0));
  });

  test('speed stops at the cap', () {
    final c = rules.init(const {}, 1).config;
    final s = ticks(rally(3000, c.lineOf(Seat.b) - 30, 0, 180, speed: c.speedMax), 1);
    expect(s.speed, c.speedMax);
    expect(s.ball.vy, -c.speedMax);
  });

  test('a miss is a point for the other seat; the next serve flies to B', () {
    final c = rules.init(const {}, 1).config;
    var s = ticks(rally(500, 1000, 0, -100, ax: 5000), 20);
    expect(s.scoreB, 1);
    expect(s.serves, 1);
    expect(s.pause, greaterThan(0));
    s = ticks(s, c.pointPause);
    expect(s.ball.vy, greaterThan(0));
  });

  test('side walls reflect the ball', () {
    final s = ticks(rally(200, 5000, -100, 50), 1);
    expect(s.ball.vx, 100);
    expect(s.ball.x, greaterThanOrEqualTo(150));
  });

  test('first to points wins; events scored, nearWin, won', () {
    final c = rules.init(const {}, 1).config;
    var s = rally(500, 1000, 0, -100, ax: 5000);
    s = PinkaniState(
      config: c,
      tick: 0,
      ball: s.ball,
      a: s.a,
      b: s.b,
      scoreA: 0,
      scoreB: c.points - 2,
      speed: 70,
      hits: 0,
      serves: 0,
      pause: 0,
      over: false,
      rng: s.rng,
    );
    final next = ticks(s, 20);
    expect(rules.events(s, const PinkaniAction.tick(20), next).map((e) => e.type), [
      GameEventType.scored,
      GameEventType.nearWin,
    ]);
    expect(next.over, isFalse);
    final r = rules.result(rules.apply(next, const PinkaniAction.timeout()))!;
    expect(r.winner, Seat.b);
    expect(r.stars, 0);
  });

  test('a long rally makes a streak event', () {
    final c = rules.init(const {}, 1).config;
    final s = rally(3000, c.lineOf(Seat.a) + 30, 0, -70, hits: c.rallyStreak - 1);
    final next = ticks(s, 1);
    expect(rules.events(s, const PinkaniAction.tick(1), next).single.type, GameEventType.streak);
  });

  test('timeout ends the game; equal score is a draw; nothing is legal after the end', () {
    final s = rules.apply(rules.init(const {}, 1), const PinkaniAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    expect(() => rules.apply(s, const PinkaniAction.tick(1)), throwsA(isA<IllegalAction>()));
    expect(rules.isLegal(s, Seat.a, const PinkaniAction.move(Seat.a, 10)), isFalse);
  });

  test('isLegal: a seat moves only its own paddle', () {
    final s = rules.init(const {}, 1);
    expect(rules.isLegal(s, Seat.a, const PinkaniAction.move(Seat.a, 10)), isTrue);
    expect(rules.isLegal(s, Seat.a, const PinkaniAction.move(Seat.b, 10)), isFalse);
    expect(rules.isLegal(s, Seat.a, const PinkaniAction.tick(0)), isFalse);
  });

  test('AI aims at the landing point, walls folded in, shifted to angle the ball away; away it goes to the middle', () {
    final c = rules.init(const {}, 1).config;
    // From x 1000 flying left at 1:1 the ball bounces off the left wall before A's line: it lands at 400.
    final s = rally(1000, 2000, -100, -100);
    expect(rules.landing(s, Seat.a), 400);
    // B stands right of the middle, so A meets the ball right of its paddle centre to send it left.
    final x = rules.aiAction(s, Seat.a, 5, Prng(3)).x;
    expect((x - (400 + c.aiAttack[4])).abs(), lessThanOrEqualTo(c.aiError[4]));
    expect(rules.aiAction(s, Seat.b, 5, Prng(3)).x, c.w ~/ 2);
  });

  test('AI level 5 never misses a serve rally against itself', () {
    var s = rules.init(const {}, 11);
    final ai = {Seat.a: seatAiPrng(11, Seat.a), Seat.b: seatAiPrng(11, Seat.b)};
    for (var t = 0; t < 3000; t++) {
      if (t % 3 == 0) {
        for (final seat in Seat.values) {
          s = rules.apply(s, rules.aiAction(s, seat, 5, ai[seat]!));
        }
      }
      s = ticks(s, 1);
    }
    expect(s.scoreA + s.scoreB, 0);
    expect(s.speed, s.config.speedMax);
  });

  test('model.dart and rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/model.dart', 'lib/src/rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
