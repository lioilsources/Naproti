import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_sirky/tg_sirky.dart';

const cfg = {
  'start': 15,
  'minStart': 12,
  'maxStart': 25,
  'maxTake': 3,
  'roundsToWin': 5,
  'aiErrorPct': [60, 45, 30, 15, 0],
};

void main() {
  test('takes pass the turn; the last match loses the round', () {
    final t = SirkyTable();
    final s0 = t.init(cfg, 3);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    expect(t.legalActions(s0, Seat.a), [for (var k = 1; k <= 3; k++) SirkyV2Action(Seat.a, k)]);
    const take2 = SirkyV2Action(Seat.a, 2);
    final s1 = t.apply(s0, take2);
    expect(s1.left, 13);
    expect(t.events(s0, take2, s1).map((e) => e.toJson()), [
      {
        'type': 'moved',
        'seat': 'a',
        'pieces': [2],
        'cells': [13, 14],
      },
      {'type': 'turnPassed', 'seat': 'b'},
    ]);
    expect(() => t.apply(s1, take2), throwsA(isA<IllegalAction>()));

    // B leaves one match: A must take it and loses the round.
    final two = SirkyV2State(s1.inner.copyWith(left: 3));
    const leaveOne = SirkyV2Action(Seat.b, 2);
    final s2 = t.apply(two, leaveOne);
    expect(t.events(two, leaveOne, s2).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.threatened,
      GameEventType.turnPassed,
    ]);
    expect(t.explain(two, leaveOne), HintReason.threat);
    expect(t.legalActions(s2, Seat.a), [const SirkyV2Action(Seat.a, 1)]);
    const last = SirkyV2Action(Seat.a, 1);
    final s3 = t.apply(s2, last);
    expect([s3.rounds(Seat.a), s3.rounds(Seat.b), s3.round, s3.turn, s3.starter], [0, 1, 2, Seat.b, Seat.b]);
    expect(s3.left, inInclusiveRange(12, 25));
    final e3 = t.events(s2, last, s3);
    expect(e3.map((e) => e.type), [
      GameEventType.moved,
      GameEventType.missed,
      GameEventType.scored,
      GameEventType.turnPassed,
    ]);
    expect(e3[2].seat, Seat.b);
    expect(e3[2].pieces, [1]);
  });

  test('near win, win, and a tied timeout is a draw', () {
    final t = SirkyTable();
    final s0 = t.init(cfg, 1);
    final four = SirkyV2State(s0.inner.copyWith(left: 1, turn: 'ai', player: 3));
    final s1 = t.apply(four, const SirkyV2Action(Seat.b, 1));
    expect(t.events(four, const SirkyV2Action(Seat.b, 1), s1).map((e) => e.type), contains(GameEventType.nearWin));
    final end = SirkyV2State(s1.inner.copyWith(left: 1, turn: 'ai'));
    final s2 = t.apply(end, const SirkyV2Action(Seat.b, 1));
    expect(s2.over, isTrue);
    expect(t.events(end, const SirkyV2Action(Seat.b, 1), s2).last.toJson(), {'type': 'won', 'seat': 'a'});
    expect(t.result(s2)!.toJson(), {
      'winner': 'a',
      'score': {'a': 5, 'b': 0},
      'stars': 3,
    });
    final tied = t.apply(SirkyV2State(s0.inner.copyWith(player: 1, ai: 1)), const SirkyV2Action.timeout());
    expect(t.result(tied)!.winner, isNull);
    expect(t.toMove(tied), isNull);
  });

  test('hints leave the opponent a losing pile', () {
    final t = SirkyTable();
    final s = t.init(cfg, 1);
    final a = t.aiAction(s, Seat.a, 5, seatAiPrng(1, Seat.a));
    expect(a, const SirkyV2Action(Seat.a, 2));
    expect(t.explain(s, a), HintReason.safe);
    expect(t.explain(s, const SirkyV2Action(Seat.a, 1)), HintReason.generic);
  });

  test('the AI plays either seat and both finish the game', () {
    for (var level = 1; level <= 5; level++) {
      final t = SirkyTable();
      var s = t.init(cfg, level * 17);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(a.by, seat);
        expect(t.legalActions(s, seat), contains(a));
        s = t.apply(s, a);
        expect(++guard, lessThan(400));
      }
      final r = t.result(s)!;
      expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
      expect([r.scoreA, r.scoreB], contains(5));
      expect(t.view(s, Seat.a).containsKey('rng'), isFalse);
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
