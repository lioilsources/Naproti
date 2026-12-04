import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_prase/tg_prase.dart';

const cfg = {
  'target': 100,
  'maxRounds': 15,
  'aiHoldAt': [10, 15, 18, 20, 20],
  'aiErrorPct': [35, 20, 10, 5, 0],
  'starMargins': [40, 15],
  'nearWin': 80,
};

PraseV2State at(PraseTable t, {int a = 0, int b = 0, String turn = 'player', int turnScore = 0, int round = 1}) {
  final s = t.init(cfg, 1);
  return PraseV2State(s.inner.copyWith(player: a, ai: b, turn: turn, turnScore: turnScore, round: round));
}

void main() {
  test('seat A starts; only the seat to move acts; hold needs a gain', () {
    final t = PraseTable();
    final s0 = t.init(cfg, 3);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.a), [const PraseV2Action.roll(Seat.a)]);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    expect(() => t.apply(s0, const PraseV2Action.hold(Seat.a)), throwsA(isA<IllegalAction>()));
    expect(() => t.apply(s0, const PraseV2Action.roll(Seat.b)), throwsA(isA<IllegalAction>()));
    final s1 = at(t, turnScore: 5);
    expect(t.legalActions(s1, Seat.a), [const PraseV2Action.roll(Seat.a), const PraseV2Action.hold(Seat.a)]);
    expect(t.view(s1, null).containsKey('rng'), isFalse);
  });

  test('rolls until a one: rolled events, then rolled low, missed and turnPassed', () {
    final t = PraseTable();
    var s = t.init(cfg, 9);
    const roll = PraseV2Action.roll(Seat.a);
    for (var guard = 0; guard < 100; guard++) {
      final next = t.apply(s, roll);
      final e = t.events(s, roll, next);
      expect(e.first.type, GameEventType.rolled);
      expect(e.first.pieces, [next.die]);
      if (next.die == 1) {
        expect(e.map((x) => x.type), [GameEventType.rolled, GameEventType.missed, GameEventType.turnPassed]);
        expect(e.first.detail, 'low');
        expect(e[1].pieces, [s.turnScore]);
        expect(e.last.seat, Seat.b);
        expect([next.turn, next.turnScore, next.bust, next.score(Seat.a)], [Seat.b, 0, true, 0]);
        return;
      }
      expect(e, hasLength(1));
      expect(e.first.detail, next.die == 6 ? 'high' : '');
      expect(next.turnScore, s.turnScore + next.die);
      s = next;
    }
    fail('no one rolled in 100 rolls');
  });

  test('hold: scored, nearWin once past the mark, turnPassed; a winning hold ends the game', () {
    final t = PraseTable();
    final s = at(t, a: 70, turnScore: 12);
    const hold = PraseV2Action.hold(Seat.a);
    final n = t.apply(s, hold);
    expect(t.events(s, hold, n).map((e) => e.type), [
      GameEventType.scored,
      GameEventType.nearWin,
      GameEventType.turnPassed,
    ]);
    expect(t.events(s, hold, n).first.pieces, [12]);
    expect([n.score(Seat.a), n.turn], [82, Seat.b]);
    final again = at(t, a: 85, turnScore: 5);
    expect(t.events(again, hold, t.apply(again, hold)).map((e) => e.type), [
      GameEventType.scored,
      GameEventType.turnPassed,
    ]);
    final win = at(t, a: 90, b: 30, turnScore: 10);
    final over = t.apply(win, hold);
    expect(t.events(win, hold, over).map((e) => e.type), [GameEventType.scored, GameEventType.won]);
    expect(t.result(over)!.toJson(), {
      'winner': 'a',
      'score': {'a': 100, 'b': 30},
      'stars': 3,
    });
    expect(t.explain(win, hold), HintReason.score);
    expect(t.explain(s, hold), HintReason.safe);
    expect(t.explain(s, const PraseV2Action.roll(Seat.a)), HintReason.risk);
    expect(t.explain(at(t), const PraseV2Action.roll(Seat.a)), HintReason.generic);
  });

  test('the last hold of seat B after the round limit decides; timeout gives only the outcome', () {
    final t = PraseTable();
    final s = at(t, a: 30, b: 25, turn: 'ai', turnScore: 5, round: 15);
    const hold = PraseV2Action.hold(Seat.b);
    final n = t.apply(s, hold);
    expect(n.over, isTrue);
    expect(t.events(s, hold, n).map((e) => e.type), [GameEventType.scored, GameEventType.draw]);
    final m = at(t, a: 30, b: 10);
    const timeout = PraseV2Action.timeout();
    final e = t.events(m, timeout, t.apply(m, timeout));
    expect(e.single.type, GameEventType.won);
    expect(e.single.seat, Seat.a);
  });

  test('the AI plays either seat at every level and the game ends', () {
    for (var level = 1; level <= 5; level++) {
      final t = PraseTable();
      var s = t.init(cfg, level * 31);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(a.by, seat);
        expect(t.legalActions(s, seat), contains(a));
        s = t.apply(s, a);
        expect(++guard, lessThan(1000));
      }
      expect(t.result(s), isNotNull);
    }
  });

  test('seat A AI banks a winning gain like seat B would', () {
    final t = PraseTable();
    final a = t.aiAction(at(t, a: 95, b: 10, turnScore: 6), Seat.a, 5, seatAiPrng(1, Seat.a));
    expect(a, const PraseV2Action.hold(Seat.a));
    final b = t.aiAction(at(t, a: 10, b: 95, turn: 'ai', turnScore: 6), Seat.b, 5, seatAiPrng(1, Seat.b));
    expect(b, const PraseV2Action.hold(Seat.b));
    expect(() => t.aiAction(at(t), Seat.b, 3, seatAiPrng(1, Seat.b)), throwsA(isA<IllegalAction>()));
  });

  test('actions round-trip through JSON', () {
    final t = PraseTable();
    for (final a in const [PraseV2Action.roll(Seat.b), PraseV2Action.hold(Seat.a), PraseV2Action.timeout()]) {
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
