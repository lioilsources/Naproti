import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kulicky/tg_kulicky.dart';

const cfg = {
  'rounds': 5,
  'holeR': 25,
  'holePoints': 3,
  'closerPoints': 1,
  'scatterA': [30, 40, 50, 60, 70],
  'scatterB': [30, 40, 50, 60, 70],
  'starMargins': [6, 3, 1],
};

/// No scatter: every shot lands where it was aimed.
final Map<String, Object?> exact = {
  ...cfg,
  'scatterA': [0],
  'scatterB': [0],
};

void main() {
  test('a round: A in the hole, B beside it; events in order', () {
    final t = KulickyTable();
    final s0 = t.init(exact, 3);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    const a = KulickyV2Action(Seat.a, 10, -5, 1);
    final s1 = t.apply(s0, a);
    expect(s1.shot(Seat.a).inHole, isTrue);
    expect(t.events(s0, a, s1).map((e) => e.toJson()), [
      {
        'type': 'scored',
        'seat': 'a',
        'cells': [10, -5],
        'detail': 'hole',
      },
      {'type': 'turnPassed', 'seat': 'b'},
    ]);
    expect(() => t.apply(s1, a), throwsA(isA<IllegalAction>()));
    const b = KulickyV2Action(Seat.b, 0, 40, 1);
    final s2 = t.apply(s1, b);
    expect([s2.pts(Seat.a), s2.pts(Seat.b), s2.round, s2.turn], [3, 0, 2, Seat.a]);
    expect(t.events(s1, b, s2).map((e) => e.type), [GameEventType.missed, GameEventType.turnPassed]);
    expect(t.view(s2, Seat.b).containsKey('rng'), isFalse);
  });

  test('the closer marble scores when neither is in the hole', () {
    final t = KulickyTable();
    final s1 = t.apply(t.init(exact, 1), const KulickyV2Action(Seat.a, 60, 0, 1));
    const b = KulickyV2Action(Seat.b, 0, -40, 1);
    final s2 = t.apply(s1, b);
    expect([s2.pts(Seat.a), s2.pts(Seat.b)], [0, 1]);
    final e = t.events(s1, b, s2);
    expect(e[1].toJson(), {
      'type': 'scored',
      'seat': 'b',
      'pieces': [1],
      'detail': 'closer',
    });
  });

  test('the AI plays either seat, aims at the hole and both finish the game', () {
    for (var level = 1; level <= 5; level++) {
      final t = KulickyTable();
      var s = t.init(cfg, level * 17);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect([a.by, a.x, a.y, a.level], [seat, 0, 0, level]);
        expect(t.legalActions(s, seat), contains(a));
        expect(t.explain(s, a), HintReason.score);
        s = t.apply(s, a);
        expect(++guard, lessThan(20));
      }
      expect(s.round, 6);
      final r = t.result(s)!;
      expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
      expect(t.events(s, const KulickyV2Action.timeout(), s), isNotEmpty);
    }
  });

  test('timeout ends the game; the open round does not count', () {
    final t = KulickyTable();
    final s1 = t.apply(t.init(exact, 1), const KulickyV2Action(Seat.a, 0, 0, 1));
    const out = KulickyV2Action.timeout();
    final s2 = t.apply(s1, out);
    expect(s2.over, isTrue);
    expect(t.result(s2)!.winner, isNull);
    expect(t.events(s1, out, s2).single.type, GameEventType.draw);
    expect(t.toMove(s2), isNull);
  });

  test('actions round-trip through JSON', () {
    final t = KulickyTable();
    for (final a in const [KulickyV2Action(Seat.b, -12, 30, 4), KulickyV2Action.timeout()]) {
      expect(t.actionFromJson(t.actionToJson(a)), a);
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
