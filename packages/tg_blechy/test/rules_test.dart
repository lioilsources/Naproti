import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_blechy/tg_blechy.dart';

const cfg = <String, Object?>{
  'widthMm': 300,
  'lengthMm': 500,
  'counterR': 11,
  'bowlR': 40,
  'startMm': 30,
  'counters': 6,
  'flicks': 10,
  'refMm': 250,
  'scatterA': 70,
  'scatterB': 70,
  'aiAimErr': [50, 35, 22, 10, 0],
  'approachMm': 70,
  'starMargins': [3, 2, 1],
};

/// No scatter: every counter lands where it was aimed.
final Map<String, Object?> exact = {...cfg, 'scatterA': 0, 'scatterB': 0};

final rules = BlechyRules();

List<String> types(BlechyState s, BlechyAction a) => [
  for (final e in rules.events(s, a, rules.apply(s, a))) e.type.name + (e.detail.isEmpty ? '' : ':${e.detail}'),
];

void main() {
  test('A starts with every counter in hand; only the first one in hand is flickable', () {
    final s = rules.init(cfg, 5);
    expect(rules.toMove(s), Seat.a);
    expect(s.flickable(Seat.a), [0]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(rules.legalActions(s, Seat.a).first, const BlechyAction(Seat.a, 0, 150, 250));
    expect(s.a.first.toJson(), {'at': 'hand', 'x': 150, 'y': 30});
    expect(s.b.first.toJson(), {'at': 'hand', 'x': 150, 'y': 470});
    expect(s.toJson().keys.toList(), ['turn', 'a', 'b', 'usedA', 'usedB', 'over', 'rng']);
    expect(rules.view(s, Seat.a).containsKey('rng'), isFalse);
  });

  test('isLegal takes any aim on the field, not other pieces, seats or aims off it', () {
    final s = rules.init(cfg, 5);
    expect(rules.isLegal(s, Seat.a, const BlechyAction(Seat.a, 0, 123, 321)), isTrue);
    expect(rules.isLegal(s, Seat.a, const BlechyAction(Seat.a, 1, 150, 250)), isFalse);
    expect(rules.isLegal(s, Seat.b, const BlechyAction(Seat.b, 0, 150, 250)), isFalse);
    expect(rules.isLegal(s, Seat.a, const BlechyAction(Seat.a, 0, 5, 250)), isFalse);
    expect(() => rules.apply(s, const BlechyAction(Seat.a, 0, 150, 499)), throwsA(isA<IllegalAction>()));
  });

  test('an exact flick into the middle scores; a miss stays and can be flicked again', () {
    var s = rules.init(exact, 1);
    const pot = BlechyAction(Seat.a, 0, 150, 250);
    expect(types(s, pot), ['moved', 'scored', 'turnPassed']);
    s = rules.apply(s, pot);
    expect(s.a[0].at, CounterAt.bowl);
    expect(s.potted(Seat.a), 1);
    s = rules.apply(s, const BlechyAction(Seat.b, 0, 150, 400));
    expect(s.b[0].toJson(), {'at': 'field', 'x': 150, 'y': 400});
    s = rules.apply(s, const BlechyAction(Seat.a, 1, 150, 100));
    expect(s.flickable(Seat.b), [0, 1]);
  });

  test('a counter on the bowl rim slides off; landing on another nudges it 2r away', () {
    var s = rules.init(exact, 7);
    // 45 mm from the middle: inside the rim, it slides out to bowlR + r = 51.
    s = rules.apply(s, const BlechyAction(Seat.a, 0, 150, 205));
    expect(s.a[0].toJson(), {'at': 'field', 'x': 150, 'y': 199});
    s = rules.apply(s, const BlechyAction(Seat.b, 0, 150, 100));
    const hit = BlechyAction(Seat.a, 1, 155, 100);
    expect(types(s, hit), ['moved', 'moved:nudge', 'missed', 'turnPassed']);
    s = rules.apply(s, hit);
    expect(s.b[0].toJson(), {'at': 'field', 'x': 133, 'y': 100});
    expect(s.a[1].toJson(), {'at': 'field', 'x': 155, 'y': 100});
  });

  test('a nudged counter that falls into the bowl scores for its owner', () {
    var s = rules.init(exact, 7);
    s = rules.apply(s, const BlechyAction(Seat.a, 0, 150, 100));
    s = rules.apply(s, const BlechyAction(Seat.b, 0, 150, 301));
    const push = BlechyAction(Seat.a, 1, 150, 302);
    expect(types(s, push), ['moved', 'moved:nudge', 'scored:nudge', 'missed', 'turnPassed']);
    final next = rules.apply(s, push);
    expect(next.b[0].toJson(), {'at': 'bowl', 'x': 150, 'y': 280});
    expect(next.potted(Seat.b), 1);
  });

  test('all six in the bowl wins at the end of the round, B still gets its flick', () {
    var s = rules.init(exact, 3);
    for (var k = 0; k < 6; k++) {
      s = rules.apply(s, BlechyAction(Seat.a, k, 150, 250));
      if (k < 5) expect(s.over, isFalse);
      s = rules.apply(s, BlechyAction(Seat.b, k, 20 + 40 * k, 100));
    }
    expect(s.over, isTrue);
    expect(rules.result(s)!.toJson(), {
      'winner': 'a',
      'score': {'a': 6, 'b': 0},
      'stars': 3,
    });
  });

  test('the game ends after both used their flicks; ties are draws', () {
    var s = rules.init(exact, 3);
    for (var k = 0; k < 10; k++) {
      s = rules.apply(s, BlechyAction(Seat.a, s.flickable(Seat.a).first, 30, 100));
      s = rules.apply(s, BlechyAction(Seat.b, s.flickable(Seat.b).first, 270, 400));
    }
    expect(s.over, isTrue);
    expect(rules.result(s)!.winner, isNull);
    expect(rules.toMove(s), isNull);
  });

  test('the AI aims at the bowl with its nearest counter; level 5 beats level 1', () {
    final s = rules.init(cfg, 11);
    final a = rules.aiAction(s, Seat.a, 5, seatAiPrng(11, Seat.a));
    expect(a, const BlechyAction(Seat.a, 0, 150, 250));
    expect(rules.explain(s, a), HintReason.risk);
    var wins = 0;
    for (var seed = 1; seed <= 40; seed++) {
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      var t = rules.init(cfg, seed);
      while (!t.over) {
        t = rules.apply(t, rules.aiAction(t, t.turn, t.turn == Seat.a ? 5 : 1, ai[t.turn]!));
      }
      if (rules.result(t)!.winner == Seat.a) wins++;
    }
    expect(wins, greaterThan(25));
  });

  test('timeout ends the game; nothing is legal after the end', () {
    final s = rules.apply(rules.init(cfg, 1), const BlechyAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    expect(rules.events(rules.init(cfg, 1), const BlechyAction.timeout(), s).map((e) => e.type), [GameEventType.draw]);
    expect(() => rules.apply(s, const BlechyAction(Seat.a, 0, 150, 250)), throwsA(isA<IllegalAction>()));
  });

  test('rules.dart and model.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/model.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
