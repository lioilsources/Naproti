import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_sipky/tg_sipky.dart';

const exact = {
  'start': 101,
  'maxRounds': 15,
  'scatterA': 0,
  'scatterB': 0,
  'starDarts': [6, 12],
};

List<GameEventType> types(List<GameEvent> e) => [for (final x in e) x.type];

void main() {
  test('a turn: T20, D20, then a bust back to 101; events in order', () {
    final t = SipkyTable();
    var s = t.init(exact, 3);
    expect(t.toMove(s), Seat.a);
    expect(t.legalActions(s, Seat.b), isEmpty);
    expect(t.legalActions(s, Seat.a), hasLength(61));

    const t20 = SipkyV2Action(Seat.a, 0, 1030);
    var n = t.apply(s, t20);
    expect([n.a, n.dart, n.hits.length], [41, 1, 1]);
    expect(t.events(s, t20, n).single.toJson(), {
      'type': 'scored',
      'seat': 'a',
      'pieces': [60],
      'detail': 'triple',
    });
    s = n;

    const d20 = SipkyV2Action(Seat.a, 0, 1660);
    n = t.apply(s, d20);
    expect(n.a, 1);
    expect(types(t.events(s, d20, n)), [GameEventType.scored, GameEventType.nearWin]);
    expect(t.explain(n, t20), HintReason.risk);
    s = n;

    n = t.apply(s, t20);
    expect([n.a, n.turn, n.dart, n.hits, n.dartsA], [101, Seat.b, 0, isEmpty, 3]);
    expect(types(t.events(s, t20, n)), [GameEventType.scored, GameEventType.missed, GameEventType.turnPassed]);
    expect(t.events(s, t20, n)[1].detail, 'bust');
    expect(() => t.apply(n, t20), throwsA(isA<IllegalAction>()));
  });

  test('an exact finish wins and gives seat A its stars', () {
    final t = SipkyTable();
    var s = t.init(exact, 1);
    for (final a in const [
      SipkyV2Action(Seat.a, 0, 1030), // 60
      SipkyV2Action(Seat.a, 0, 574), // 20
    ]) {
      s = t.apply(s, a);
    }
    expect(s.a, 21);
    final aim = t.aiAction(s, Seat.a, 5, seatAiPrng(1, Seat.a));
    expect(t.explain(s, aim), HintReason.score);
    final n = t.apply(s, aim);
    expect(n.over, isTrue);
    expect(types(t.events(s, aim, n)).last, GameEventType.won);
    expect(t.result(n)!.toJson(), {
      'winner': 'a',
      'score': {'a': 101, 'b': 0},
      'stars': 3,
      'left': {'a': 0, 'b': 101},
      'darts': {'a': 3, 'b': 0},
    });
  });

  test('the AI plays either seat, its throw is a legal action, and the game ends', () {
    for (var level = 1; level <= 5; level++) {
      final t = SipkyTable();
      var s = t.init({...exact, 'scatterA': 300, 'scatterB': 100}, level * 31);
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
      final r = t.result(s)!;
      expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
      expect(t.view(s, null).containsKey('rng'), isFalse);
    }
  });

  test('max rounds and timeout end the game; lower remaining wins', () {
    final t = SipkyTable();
    var s = t.init({...exact, 'maxRounds': 1}, 5);
    for (var i = 0; i < 3; i++) {
      s = t.apply(s, const SipkyV2Action(Seat.a, 3000, 0));
    }
    for (var i = 0; i < 3; i++) {
      s = t.apply(s, const SipkyV2Action(Seat.b, 0, 574));
    }
    expect([s.round, s.over, s.b], [2, true, 41]);
    expect(t.result(s)!.winner, Seat.b);
    final o = t.apply(t.init(exact, 5), const SipkyV2Action.timeout());
    expect(t.result(o)!.winner, isNull);
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
