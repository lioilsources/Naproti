import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kostky/tg_kostky.dart';

const cfg = {
  'bonusAt': 63,
  'bonus': 35,
  'aiErrorPct': [40, 25, 12, 5, 0],
  'starMargins': [60, 20],
};

void main() {
  test('a turn: roll, keep, score; events in order', () {
    final t = KostkyTable();
    final s0 = t.init(cfg, 3);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    const roll = KostkyV2Action.roll(Seat.a, []);
    final s1 = t.apply(s0, roll);
    final e1 = t.events(s0, roll, s1);
    expect(e1.single.type, GameEventType.rolled);
    expect(e1.single.cells, [0, 1, 2, 3, 4]);
    expect(e1.single.pieces, s1.dice);
    const reroll = KostkyV2Action.roll(Seat.a, [0, 1]);
    final s2 = t.apply(s1, reroll);
    expect(t.events(s1, reroll, s2).single.cells, [2, 3, 4]);
    expect(s2.dice.sublist(0, 2), s1.dice.sublist(0, 2));
    const score = KostkyV2Action.score(Seat.a, 12);
    final s3 = t.apply(s2, score);
    final e3 = t.events(s2, score, s3);
    expect(e3.map((e) => e.type), [GameEventType.scored, GameEventType.turnPassed]);
    expect(e3.first.pieces, [s2.dice.fold<int>(0, (a, b) => a + b)]);
    expect(t.explain(s2, score), HintReason.score);
    expect(s3.turn, Seat.b);
    expect(() => t.apply(s3, roll), throwsA(isA<IllegalAction>()));
  });

  test('the AI plays either seat and both finish the game', () {
    for (var level = 1; level <= 5; level++) {
      final t = KostkyTable();
      var s = t.init(cfg, level * 17);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(a.by, seat);
        expect(t.legalActions(s, seat), contains(a));
        s = t.apply(s, a);
        expect(++guard, lessThan(200));
      }
      expect(s.table(Seat.a).every((v) => v >= 0), isTrue);
      expect(s.table(Seat.b).every((v) => v >= 0), isTrue);
      final r = t.result(s)!;
      expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
    }
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
