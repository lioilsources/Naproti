import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_reversi/tg_reversi.dart';

const cfg = {
  'aiDepth': [1, 2, 3, 4, 5],
  'aiErrorPct': [35, 20, 10, 5, 0],
  'star3Margin': 20,
};

/// A v2 state with [board] (v2 characters) and [turn] to move.
ReversiV2State v2With(ReversiTable t, String board, Seat turn) {
  final s = t.init(cfg, 1).inner;
  return ReversiV2State(
    ReversiState(
      board: boardToGtt(board),
      turn: turn == Seat.a ? 'player' : 'ai',
      plies: 0,
      passes: 0,
      over: false,
      winner: '',
      byCount: false,
      rng: s.rng,
    ),
  );
}

void main() {
  test('start, a move flips a disc; events moved, captured, turnPassed', () {
    final t = ReversiTable();
    final s0 = t.init(cfg, 3);
    expect(t.toMove(s0), Seat.a);
    expect(s0.board[27], 'b');
    expect(s0.board[28], 'a');
    expect(t.legalActions(s0, Seat.b), isEmpty);
    expect(t.legalActions(s0, Seat.a).map((a) => a.cell), [19, 26, 37, 44]);
    const a = ReversiV2Action(Seat.a, 19);
    final s1 = t.apply(s0, a);
    expect(s1.board[19], 'a');
    expect(s1.board[27], 'a');
    expect(s1.turn, Seat.b);
    final e = t.events(s0, a, s1);
    expect(e.map((x) => x.type), [GameEventType.moved, GameEventType.captured, GameEventType.turnPassed]);
    expect(e[0].cells, [19]);
    expect(e[1].cells, [27]);
    expect(e[2].seat, Seat.b);
    expect(() => t.apply(s1, a), throwsA(isA<IllegalAction>()));
    expect(t.view(s1, Seat.b), t.stateToJson(s1));
  });

  test('a seat without a move may only pass; the pass is a turnPassed with detail pass', () {
    final t = ReversiTable();
    // A has no move: its only disc at 0 cannot bracket anything, B's discs are far away.
    final board = 'a${'.' * 9}bb${'.' * 52}';
    final s = v2With(t, board, Seat.a);
    final legal = t.legalActions(s, Seat.a);
    expect(legal, [const ReversiV2Action(Seat.a, -1)]);
    expect(legal.single.isPass, isTrue);
    final next = t.apply(s, legal.single);
    final e = t.events(s, legal.single, next);
    expect(e.single.type, GameEventType.turnPassed);
    expect(e.single.detail, 'pass');
    expect(e.single.seat, Seat.b);
  });

  test('hints: a corner is safe', () {
    final t = ReversiTable();
    // A at 2 brackets B at 1 from the corner 0.
    final board = '.ba${'.' * 61}';
    final s = v2With(t, board, Seat.a);
    expect(t.explain(s, const ReversiV2Action(Seat.a, 0)), HintReason.safe);
  });

  test('the AI plays either seat to the end; result and score match the board', () {
    for (var level = 1; level <= 5; level += 2) {
      final t = ReversiTable();
      var s = t.init(cfg, level * 7);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(a.by, seat);
        expect(t.legalActions(s, seat), contains(a));
        expect(t.explain(s, a), isA<HintReason>());
        final next = t.apply(s, a);
        final e = t.events(s, a, next);
        if (next.over) expect(e.last.type, anyOf(GameEventType.won, GameEventType.draw));
        s = next;
        expect(++guard, lessThan(130));
      }
      final r = t.result(s)!;
      expect(r.scoreA, 10 * s.discsOf(Seat.a));
      expect(r.scoreB, 10 * s.discsOf(Seat.b));
      expect(r.toJson()['discs'], {'a': s.discsOf(Seat.a), 'b': s.discsOf(Seat.b)});
    }
  });

  test('timeout decides by count with one star at most', () {
    final t = ReversiTable();
    final s0 = t.init(cfg, 5);
    final s1 = t.apply(s0, const ReversiV2Action(Seat.a, 19));
    const to = ReversiV2Action.timeout();
    final s2 = t.apply(s1, to);
    expect(s2.over, isTrue);
    expect(t.events(s1, to, s2).single.type, GameEventType.won);
    final r = t.result(s2)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 1);
    expect(t.actionFromJson(to.toJson()), to);
    expect(t.actionFromJson({'by': 'b', 'cell': 20}), const ReversiV2Action(Seat.b, 20));
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
