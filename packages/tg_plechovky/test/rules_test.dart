import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_plechovky/tg_plechovky.dart';

final rules = PlechovkyRules();
final config = PlechovkyConfig.fromTuning(defaultTuning.games.plechovky);

PlechovkyState fresh() => rules.start(config);

PlechovkyAction at(Seat s, int x, int power, [int angle = 0]) => PlechovkyAction(s, x, angle, power);

void main() {
  test('integer trig: sin and cos of whole degrees, × 10000', () {
    expect(sinDeg(0), 0);
    expect(sinDeg(90), 10000);
    expect(sinDeg(30), closeTo(5000, 20));
    expect(sinDeg(-30), -sinDeg(30));
    expect(cosDeg(0), 10000);
    expect(cosDeg(60), closeTo(5000, 20));
  });

  test('a fresh pyramid: six standing cans, rows touching without overlap', () {
    final s = fresh();
    expect(s.standing, 6);
    expect(s.turn, Seat.a);
    expect(s.round, 1);
    final h = config.homes;
    final dx = h[3].x - h[0].x, dy = h[3].y - h[0].y;
    expect(dx * dx + dy * dy, greaterThanOrEqualTo(4 * config.canR * config.canR));
  });

  test('a can falls with its support: a hit in the base middle brings the upper rows down', () {
    final s = rules.apply(fresh(), at(Seat.a, config.canX, 60));
    expect(s.last.down, containsAll([1, 3, 4, 5]));
    expect(s.cans[5].up, isFalse);
    expect(s.balls, 1);
    expect(s.turn, Seat.a);
  });

  test('a soft throw falls short and knocks nothing', () {
    final s = rules.apply(fresh(), at(Seat.a, config.canX, 20));
    expect(s.last.down, isEmpty);
    expect(s.last.ball, 'rest');
    expect(rules.events(fresh(), at(Seat.a, config.canX, 20), s).first.type, GameEventType.missed);
  });

  test('three balls end the turn; all six with one ball earn the bonus', () {
    var s = fresh();
    for (var i = 0; i < config.balls; i++) {
      s = rules.apply(s, at(Seat.a, config.laneX[0], 50, -config.maxAngle));
    }
    expect(s.turn, Seat.b);
    expect(s.scoresA, [0]);
    expect(s.standing, 6);
    final before = s;
    s = rules.apply(s, at(Seat.b, config.canX - config.canR, 100));
    expect(s.last.cleared, isTrue);
    expect(s.scoresB, [6 + config.clearBonus[0]]);
    expect(s.round, 2);
    expect(s.turn, Seat.a);
    final ev = rules.events(before, at(Seat.b, config.canX - config.canR, 100), s);
    expect(ev.first.detail, 'clear');
    expect(ev.last.type, GameEventType.turnPassed);
  });

  test('legality: own turn, lane, angle and power ranges', () {
    final s = fresh();
    expect(rules.isLegal(s, Seat.a, at(Seat.a, config.canX, 50)), isTrue);
    expect(rules.isLegal(s, Seat.b, at(Seat.b, config.canX, 50)), isFalse);
    expect(rules.isLegal(s, Seat.a, at(Seat.a, config.laneX[0] - 1, 50)), isFalse);
    expect(rules.isLegal(s, Seat.a, at(Seat.a, config.canX, 50, config.maxAngle + 1)), isFalse);
    expect(rules.isLegal(s, Seat.a, at(Seat.a, config.canX, 0)), isFalse);
    expect(rules.isLegal(s, Seat.a, at(Seat.a, config.canX, 101)), isFalse);
    expect(() => rules.apply(s, at(Seat.b, config.canX, 50)), throwsA(isA<IllegalAction>()));
    expect(rules.legalActions(s, Seat.a), hasLength(18));
    expect(rules.legalActions(s, Seat.b), isEmpty);
  });

  test('guides play a whole game: every AI throw is legal, 5 turns each, a result', () {
    for (var seed = 1; seed <= 4; seed++) {
      var s = fresh();
      final ai = {for (final q in Seat.values) q: seatAiPrng(seed, q)};
      while (!s.over) {
        final a = rules.aiAction(s, s.turn, 1 + seed, ai[s.turn]!);
        expect(rules.isLegal(s, s.turn, a), isTrue);
        s = rules.apply(s, a);
      }
      expect(s.scoresA, hasLength(config.rounds));
      expect(s.scoresB, hasLength(config.rounds));
      final r = rules.result(s)!;
      expect(r.scoreA, s.total(Seat.a));
      expect(r.winner, r.scoreA == r.scoreB ? null : (r.scoreA > r.scoreB ? Seat.a : Seat.b));
    }
  });

  test('the strongest guide scores more than the weakest', () {
    int avg(int level) {
      var sum = 0;
      for (var seed = 1; seed <= 6; seed++) {
        var s = fresh();
        final ai = seatAiPrng(seed, Seat.a);
        while (s.scoresA.length < 3) {
          s = rules.apply(s, s.turn == Seat.a ? rules.aiAction(s, Seat.a, level, ai) : at(Seat.b, 12000, 5));
        }
        sum += s.total(Seat.a);
      }
      return sum;
    }

    expect(avg(5), greaterThan(avg(1)));
  });

  test('timeout counts only the turns both seats finished', () {
    var s = rules.apply(fresh(), at(Seat.a, config.canX, 60));
    s = rules.apply(s, const PlechovkyAction.timeout());
    final r = rules.result(s)!;
    expect(r.winner, isNull);
    expect(r.toJson()['score'], {'a': 0, 'b': 0});
    expect(r.stars, 0);
  });

  test('the rules do not import Flutter', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/throw.dart', 'lib/src/config.dart']) {
      expect(File(f).readAsStringSync().contains('package:flutter'), isFalse, reason: f);
    }
  });
}
