import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_bowling/tg_bowling.dart';

Map<String, Object?> cfg({int frames = 5, int level = 1}) => {
  ...bowlingConfigJson(defaultTuning.games.bowling, levelA: level, levelB: level),
  'frames': frames,
};

BowlingV2Action gutter(Seat s) => BowlingV2Action.roll(s, defaultTuning.games.bowling.ballR, -2000000, 100);

void main() {
  test('frames and running totals, the last frame holding its bonus rolls', () {
    expect(bowlingScore(List.filled(12, 10), 10), 300);
    expect(bowlingScore(List.filled(7, 10), 5), 150);
    expect(bowlingScore([7, 3, 10, 2, 1], 3), 20 + 13 + 3);
    final f = bowlingFrames([10, 7, 3, 4], 3);
    expect(
      [for (final x in f) x.rolls],
      [
        [10],
        [7, 3],
        [4],
      ],
    );
    expect([for (final x in f) x.total], [20, 34, 38]);
    for (final rolls in [
      [10, 3, 4],
      [7, 3, 2],
      [10],
      List.filled(21, 5),
    ]) {
      expect(bowlingScore(rolls, 10), bowlingTotal(rolls), reason: '$rolls');
    }
    expect(bowlingMarks([10]), ['X']);
    expect(bowlingMarks([7, 3]), ['7', '/']);
    expect(bowlingMarks([0, 10, 10]), ['-', '/', 'X']);
    expect(bowlingMarks([10, 10, 4]), ['X', 'X', '4']);
  });

  test('seats take turns by whole frames; gutters, then the last frame ends the game', () {
    final t = BowlingTable();
    var s = t.init(cfg(frames: 2), 3);
    expect(t.toMove(s), Seat.a);
    expect(t.legalActions(s, Seat.b), isEmpty);
    expect(() => t.apply(s, gutter(Seat.b)), throwsA(isA<IllegalAction>()));
    final a1 = t.apply(s, gutter(Seat.a));
    expect(t.events(s, gutter(Seat.a), a1).single.type, GameEventType.missed);
    expect(
      [a1.turn, a1.a.roll, a1.a.rolls],
      [
        Seat.a,
        2,
        [0],
      ],
    );
    final a2 = t.apply(a1, gutter(Seat.a));
    expect(t.events(a1, gutter(Seat.a), a2).map((e) => e.type), [GameEventType.missed, GameEventType.turnPassed]);
    expect([a2.turn, a2.a.frame], [Seat.b, 2]);
    s = a2;
    for (final seat in [Seat.b, Seat.b, Seat.a, Seat.a, Seat.b]) {
      s = t.apply(s, gutter(seat));
    }
    expect([s.over, s.a.over, s.b.over], [false, true, false]);
    final prev = s;
    s = t.apply(s, gutter(Seat.b));
    expect(s.over, isTrue);
    expect(t.toMove(s), isNull);
    expect(t.events(prev, gutter(Seat.b), s).last.type, GameEventType.draw);
    final r = t.result(s)!;
    expect(r.toJson(), {
      'winner': 'draw',
      'score': {'a': 0, 'b': 0},
      'stars': 0,
      'rolls': {
        'a': [0, 0, 0, 0],
        'b': [0, 0, 0, 0],
      },
    });
  });

  test('a strike is reported with all pins and passes the turn; seat lanes have their own rng', () {
    final t = BowlingTable();
    for (var seed = 1; seed < 200; seed++) {
      final s = t.init(cfg(), seed);
      expect(s.a.rng, isNot(s.b.rng));
      final mid = defaultTuning.games.bowling.laneW ~/ 2;
      final a = BowlingV2Action.roll(Seat.a, mid, mid, 80);
      final n = t.apply(s, a);
      if (n.a.lastKnocked != 10) continue;
      final e = t.events(s, a, n);
      expect(e.first.type, GameEventType.scored);
      expect(e.first.detail, 'strike');
      expect(e.first.pieces, List.generate(10, (i) => i));
      expect(e.last.type, GameEventType.turnPassed);
      expect(n.turn, Seat.b);
      return;
    }
    fail('no strike in 200 seeds');
  });

  test('the AI plays either seat with a legal roll and both finish', () {
    for (var level = 1; level <= 5; level++) {
      final t = BowlingTable();
      var s = t.init(cfg(frames: 2, level: 2), level * 13);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(t.legalActions(s, seat), contains(a));
        s = t.apply(s, a);
        expect(++guard, lessThan(20));
      }
      expect(t.result(s), isNotNull);
      expect(t.view(s, Seat.a)['a'], isNot(contains('rng')));
    }
  });

  test('timeout ends the game; nothing is legal after it', () {
    final t = BowlingTable();
    final s = t.apply(t.init(cfg(), 1), const BowlingV2Action.timeout());
    expect(s.over, isTrue);
    expect(t.events(t.init(cfg(), 1), const BowlingV2Action.timeout(), s).single.type, GameEventType.draw);
    expect(() => t.apply(s, gutter(Seat.a)), throwsA(isA<IllegalAction>()));
    expect(t.actionFromJson(gutter(Seat.a).toJson()), gutter(Seat.a));
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
