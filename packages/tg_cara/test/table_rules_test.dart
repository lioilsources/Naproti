import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_cara/tg_cara.dart';

const cfg = {
  'rounds': 3,
  'linePoints': 3,
  'roundPoints': 1,
  'scatterA': 28,
  'scatterB': 28,
  'aiAim': [90, 70, 55, 40, 28],
  'aimMin': -240,
  'aimMax': 60,
  'starMargins': [5, 3, 1],
};

/// No scatter: every coin lands where it was aimed.
final Map<String, Object?> exact = {...cfg, 'scatterA': 0, 'scatterB': 0};

List<Map<String, Object?>> ev(CaraTable t, CaraV2State s, CaraV2Action a) => [
  for (final e in t.events(s, a, t.apply(s, a))) e.toJson(),
];

void main() {
  test('seat A throws first; the legal aims are every mm of the range', () {
    final t = CaraTable();
    final s = t.init(cfg, 5);
    expect(t.toMove(s), Seat.a);
    expect(t.legalActions(s, Seat.b), isEmpty);
    final legal = t.legalActions(s, Seat.a);
    expect(legal, hasLength(60 + 240 + 1));
    expect(legal.first, const CaraV2Action(Seat.a, -240));
    expect(legal.last, const CaraV2Action(Seat.a, 60));
    expect(s.toJson().keys.toList(), ['round', 'turn', 'a', 'b', 'coinA', 'coinB', 'over', 'rng']);
    expect(t.view(s, Seat.a).containsKey('rng'), isFalse);
  });

  test('wrong seat, aim out of range and moves after the end are illegal', () {
    final t = CaraTable();
    final s = t.init(cfg, 5);
    expect(() => t.apply(s, const CaraV2Action(Seat.b, -20)), throwsA(isA<IllegalAction>()));
    expect(() => t.apply(s, const CaraV2Action(Seat.a, -241)), throwsA(isA<IllegalAction>()));
    expect(() => t.apply(s, const CaraV2Action(Seat.a, 61)), throwsA(isA<IllegalAction>()));
    final over = t.apply(s, const CaraV2Action.timeout());
    expect(over.over, isTrue);
    expect(t.toMove(over), isNull);
    expect(() => t.apply(over, const CaraV2Action(Seat.a, -20)), throwsA(isA<IllegalAction>()));
    expect(t.events(s, const CaraV2Action.timeout(), over).map((e) => e.type), [GameEventType.draw]);
  });

  test('the closer coin takes the round point', () {
    final t = CaraTable();
    final s0 = t.init(exact, 1);
    const a = CaraV2Action(Seat.a, -20);
    expect(ev(t, s0, a), [
      {
        'type': 'moved',
        'seat': 'a',
        'pieces': [-20],
      },
      {'type': 'turnPassed', 'seat': 'b'},
    ]);
    final s1 = t.apply(s0, a);
    expect(s1.thrown(Seat.a), isTrue);
    expect(s1.thrown(Seat.b), isFalse);
    const b = CaraV2Action(Seat.b, -35);
    final s2 = t.apply(s1, b);
    expect([s2.round, s2.turn, s2.pointsOf(Seat.a), s2.pointsOf(Seat.b)], [2, Seat.a, 1, 0]);
    expect(CaraTable.closer(s2), Seat.a);
    expect(s2.thrown(Seat.b), isTrue);
    expect(ev(t, s1, b), [
      {
        'type': 'moved',
        'seat': 'b',
        'pieces': [-35],
      },
      {
        'type': 'scored',
        'seat': 'a',
        'pieces': [1],
      },
      {'type': 'turnPassed', 'seat': 'a'},
    ]);
  });

  test('a coin over the line is burnt; a coin on the line scores line points', () {
    final t = CaraTable();
    final s1 = t.apply(t.init(exact, 1), const CaraV2Action(Seat.a, 10));
    expect(s1.coinOf(Seat.a).burnt, isTrue);
    const line = CaraV2Action(Seat.b, 0);
    final s2 = t.apply(s1, line);
    expect([s2.pointsOf(Seat.a), s2.pointsOf(Seat.b)], [0, 3]);
    expect(CaraTable.closer(s2), isNull);
    expect(t.events(s1, line, s2).map((e) => e.toJson()).toList(), [
      {
        'type': 'moved',
        'seat': 'b',
        'pieces': [0],
        'detail': 'line',
      },
      {
        'type': 'scored',
        'seat': 'b',
        'pieces': [3],
        'detail': 'line',
      },
      {'type': 'turnPassed', 'seat': 'a'},
    ]);
    expect(ev(t, t.init(exact, 1), const CaraV2Action(Seat.a, 10)).map((e) => e['type']), [
      'moved',
      'missed',
      'turnPassed',
    ]);
  });

  test('after the last round the game ends with won', () {
    final t = CaraTable();
    var s = t.init(exact, 1);
    for (var r = 0; r < 3; r++) {
      s = t.apply(s, const CaraV2Action(Seat.a, -5));
      final b = r == 2 ? const CaraV2Action(Seat.b, -50) : const CaraV2Action(Seat.b, -60);
      final next = t.apply(s, b);
      if (r == 2) expect(t.events(s, b, next).last.toJson(), {'type': 'won', 'seat': 'a'});
      s = next;
    }
    final r = t.result(s)!;
    expect([r.winner, r.scoreA, r.scoreB, r.stars], [Seat.a, 3, 0, 2]);
    expect(r.toJson(), {
      'winner': 'a',
      'score': {'a': 3, 'b': 0},
      'stars': 2,
    });
  });

  test('the AI aims short of the line for both seats; the hint says safe or risk', () {
    final t = CaraTable();
    final s0 = t.init(cfg, 9);
    final a = t.aiAction(s0, Seat.a, 5, seatAiPrng(9, Seat.a));
    expect(a, const CaraV2Action(Seat.a, -28));
    expect(t.legalActions(s0, Seat.a), contains(a));
    expect(t.explain(s0, a), HintReason.safe);
    expect(t.explain(s0, const CaraV2Action(Seat.a, -10)), HintReason.risk);
    expect(() => t.aiAction(s0, Seat.b, 1, seatAiPrng(9, Seat.b)), throwsA(isA<IllegalAction>()));
    final s1 = t.apply(s0, a);
    expect(t.aiAction(s1, Seat.b, 1, seatAiPrng(9, Seat.b)), const CaraV2Action(Seat.b, -90));
  });

  test('actions round-trip through JSON', () {
    final t = CaraTable();
    for (final a in [const CaraV2Action(Seat.b, -12), const CaraV2Action.timeout()]) {
      expect(t.actionFromJson(t.actionToJson(a)), a);
    }
  });
}
