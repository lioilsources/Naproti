import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kulecnik/tg_kulecnik.dart';

final cfg = kulecnikConfigJson(defaultTuning.games.kulecnik);
final junior = kulecnikConfigJson(defaultTuning.games.kulecnik, junior: true);

void main() {
  test('A breaks; a shot that hits nothing is a foul and passes the turn', () {
    final t = KulecnikTable();
    final s0 = t.init(cfg, 1);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    expect(t.legalActions(s0, Seat.a), isNotEmpty);
    final cue = s0.balls[0];
    // Straight down, away from the rack.
    final miss = KulecnikV2Action.shot(Seat.a, cue.x, cue.y - 10000, 5);
    expect(t.isLegal(s0, Seat.a, miss), isTrue);
    expect(t.isLegal(s0, Seat.b, miss), isFalse);
    final s1 = t.apply(s0, miss);
    expect([s1.inner.last.foul, s1.turn, s1.shots], [true, Seat.b, 1]);
    final e = t.events(s0, miss, s1);
    expect(e.map((x) => x.type), [GameEventType.missed, GameEventType.turnPassed]);
    expect(e.first.detail, 'foul');
    expect(e.last.seat, Seat.b);
    expect(t.explain(s0, miss), HintReason.generic);
    expect(() => t.apply(s1, miss), throwsA(isA<IllegalAction>()));
    expect(
      () => t.apply(s1, KulecnikV2Action.shot(Seat.b, s1.balls[0].x, s1.balls[0].y, 50)),
      throwsA(isA<IllegalAction>()),
    );
    expect(s1.toJson()['last'], {'by': 'a', 'firstHit': -1, 'pots': <int>[], 'foul': true});
  });

  test('timeout ends the game: open table is a draw', () {
    final t = KulecnikTable();
    final s0 = t.init(cfg, 2);
    const a = KulecnikV2Action.timeout();
    final s1 = t.apply(s0, a);
    expect(t.toMove(s1), isNull);
    expect(t.events(s0, a, s1).single.type, GameEventType.draw);
    expect(t.result(s1)!.toJson(), {
      'winner': 'draw',
      'score': {'a': 0, 'b': 0},
      'stars': 0,
      'left': {'a': 7, 'b': 7},
    });
  });

  test('junior takes balls off: four per group, the rest is the same table', () {
    final t = KulecnikTable();
    final s = t.init(junior, 3);
    final on = [
      for (var i = 1; i < 16; i++)
        if (s.balls[i].on) i,
    ];
    expect(on, [1, 2, 3, 7, 8, 9, 10, 11, 14]);
    expect(s.left(Seat.a), 4);
    expect(
      () => t.init({
        ...cfg,
        'removed': [4, 5],
      }, 1),
      throwsArgumentError,
    );
  });

  test('the AI plays either seat: same shot for A as for B on the mirrored table', () {
    final t = KulecnikTable();
    final s0 = t.init(cfg, 4);
    final a = t.aiAction(s0, Seat.a, 5, seatAiPrng(4, Seat.a));
    expect([a.by, a.power], [Seat.a, 100]);
    expect(t.isLegal(s0, Seat.a, a), isTrue);
    expect(() => t.aiAction(s0, Seat.b, 5, seatAiPrng(4, Seat.b)), throwsA(isA<IllegalAction>()));
  });

  test('AI against AI finishes with consistent results and events', () {
    for (final c in [cfg, junior]) {
      for (var level = 1; level <= 5; level += 2) {
        final t = KulecnikTable();
        var s = t.init(c, level);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
        var guard = 0;
        while (!s.over) {
          final seat = t.toMove(s)!;
          final a = t.aiAction(s, seat, level, ai[seat]!);
          expect(t.isLegal(s, seat, a), isTrue);
          final next = t.apply(s, a);
          final e = t.events(s, a, next);
          expect(e.first.seat, seat);
          s = next;
          expect(++guard, lessThan(400));
        }
        final r = t.result(s)!;
        expect(r.scoreA, s.potted(Seat.a));
        expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
        expect(t.view(s, Seat.a), t.stateToJson(s));
      }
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
