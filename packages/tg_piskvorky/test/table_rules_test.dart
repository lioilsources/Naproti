import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_piskvorky/tg_piskvorky.dart';

const cfg = {
  'size': 15,
  'aiErrorPct': [40, 25, 12, 5, 0],
  'defensePct': [50, 70, 90, 100, 110],
  'fastMoves': 15,
};
const junior = {
  'size': 3,
  'line': 3,
  'aiErrorPct': [40, 25, 12, 5, 0],
  'defensePct': [50, 70, 90, 100, 110],
  'fastMoves': 15,
};

PiskvorkyV2State playAll(PiskvorkyTable t, PiskvorkyV2State s, List<int> cells) {
  for (final c in cells) {
    s = t.apply(s, PiskvorkyV2Action(t.toMove(s)!, c));
  }
  return s;
}

void main() {
  test('seats take turns; a stone, then events in order', () {
    final t = PiskvorkyTable();
    final s0 = t.init(cfg, 3);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    expect(t.legalActions(s0, Seat.a), hasLength(225));
    const a = PiskvorkyV2Action(Seat.a, 112);
    final s1 = t.apply(s0, a);
    expect(s1.board[112], 'a');
    expect(s1.turn, Seat.b);
    final e = t.events(s0, a, s1);
    expect(e.map((x) => x.type), [GameEventType.moved, GameEventType.turnPassed]);
    expect(e.first.cells, [112]);
    expect(() => t.apply(s1, const PiskvorkyV2Action(Seat.b, 112)), throwsA(isA<IllegalAction>()));
    expect(() => t.apply(s1, const PiskvorkyV2Action(Seat.a, 0)), throwsA(isA<IllegalAction>()));
  });

  test('five in a row wins; won carries the line, nearWin and blocked fire', () {
    final t = PiskvorkyTable();
    // A builds 0..3 on row 0, B plays on row 2.
    var s = playAll(t, t.init(cfg, 1), [0, 30, 1, 31, 2, 32]);
    const four = PiskvorkyV2Action(Seat.a, 3);
    final s4 = t.apply(s, four);
    final e4 = t.events(s, four, s4);
    expect(e4.map((x) => x.type), [GameEventType.moved, GameEventType.nearWin, GameEventType.turnPassed]);
    expect(e4[1].cells, [4]);
    const block = PiskvorkyV2Action(Seat.b, 4);
    final s5 = t.apply(s4, block);
    expect(t.events(s4, block, s5).map((x) => x.type), contains(GameEventType.blocked));
    expect(t.explain(s4, block), HintReason.block);
    s = playAll(t, s5, [45, 33]);
    // B now has 30..33: 29 or 34 wins.
    expect(t.explain(s, const PiskvorkyV2Action(Seat.a, 34)), HintReason.block);
    s = playAll(t, s, [60]);
    const win = PiskvorkyV2Action(Seat.b, 34);
    final w = t.apply(s, win);
    final ew = t.events(s, win, w);
    expect(ew.last.type, GameEventType.won);
    expect(ew.last.seat, Seat.b);
    expect(ew.last.cells, [30, 31, 32, 33, 34]);
    final r = t.result(w)!;
    expect(r.winner, Seat.b);
    expect(r.toJson()['score'], {'a': 0, 'b': (225 - 12) * 10});
    expect(r.stars, 0);
  });

  test('junior 3 × 3: three in a row wins, also on the last cell', () {
    final t = PiskvorkyTable();
    var s = playAll(t, t.init(junior, 1), [0, 4, 1, 2]);
    expect(t.explain(s, const PiskvorkyV2Action(Seat.a, 6)), HintReason.block);
    s = playAll(t, s, [6, 3, 5, 8]);
    // a: 0 1 6 5, b: 4 2 3 8; last cell 7 makes no line for A -> draw.
    final last = t.apply(s, const PiskvorkyV2Action(Seat.a, 7));
    expect(last.over, isTrue);
    expect(t.result(last)!.winner, isNull);
    final won = playAll(t, t.init(junior, 1), [0, 4, 1, 5, 2]);
    expect(won.over, isTrue);
    expect(won.winner, Seat.a);
    expect(t.result(won)!.stars, 3);
  });

  test('the AI plays either seat to the end, also in the junior variant', () {
    for (final c in [
      cfg,
      junior,
      {...cfg, 'size': 9},
    ]) {
      for (var level = 1; level <= 5; level++) {
        final t = PiskvorkyTable();
        var s = t.init(c, level * 7);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
        var guard = 0;
        while (!s.over) {
          final seat = t.toMove(s)!;
          final a = t.aiAction(s, seat, level, ai[seat]!);
          expect(a.by, seat);
          expect(t.legalActions(s, seat), contains(a));
          s = t.apply(s, a);
          expect(++guard, lessThanOrEqualTo(225));
        }
        expect(t.result(s), isNotNull);
      }
    }
  });

  test('junior AI takes its own line, else blocks', () {
    final t = PiskvorkyTable();
    final noErr = {
      ...junior,
      'aiErrorPct': [0, 0, 0, 0, 0],
    };
    final s = playAll(t, t.init(noErr, 1), [0, 4, 1]);
    expect(t.aiAction(s, Seat.b, 1, seatAiPrng(1, Seat.b)).cell, 2);
    final s2 = playAll(t, t.init(noErr, 1), [0, 3, 1, 4, 8]);
    expect(t.aiAction(s2, Seat.b, 1, seatAiPrng(1, Seat.b)).cell, 5);
  });

  test('timeout is a draw; view has no rng', () {
    final t = PiskvorkyTable();
    final s = t.init(cfg, 2);
    const a = PiskvorkyV2Action.timeout();
    final n = t.apply(s, a);
    expect(t.events(s, a, n).single.type, GameEventType.draw);
    expect(t.view(n, Seat.a).containsKey('rng'), isFalse);
    expect(t.actionFromJson(t.actionToJson(const PiskvorkyV2Action(Seat.b, 7))), const PiskvorkyV2Action(Seat.b, 7));
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart', 'lib/src/session.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
