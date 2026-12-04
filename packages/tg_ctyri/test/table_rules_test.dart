import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_ctyri/tg_ctyri.dart';

const cfg = {
  'aiDepth': [1, 2, 3, 5, 7],
  'aiErrorPct': [35, 20, 10, 5, 0],
  'fastMoves': 12,
};

/// A state with GTT discs (`x` = A, `o` = B) on the given holes.
CtyriV2State at(CtyriTable r, Map<int, String> discs, {String turn = 'player', int moves = 0}) {
  final s = r.init(cfg, 1);
  return CtyriV2State(
    CtyriState(
      board: [for (var i = 0; i < 42; i++) discs[i] ?? '.'].join(),
      turn: turn,
      moves: moves,
      over: false,
      winner: '',
      rng: s.inner.rng,
    ),
  );
}

void main() {
  test('seat A starts, B has no drops out of turn, discs land at the bottom', () {
    final r = CtyriTable();
    final s = r.init(cfg, 42);
    expect(s.board, '.' * 42);
    expect(r.toMove(s), Seat.a);
    expect(r.legalActions(s, Seat.a), hasLength(7));
    expect(r.legalActions(s, Seat.b), isEmpty);
    final n = r.apply(s, const CtyriV2Action(Seat.a, 3));
    expect(n.board[38], 'a');
    expect(r.toMove(n), Seat.b);
    expect(() => r.apply(n, const CtyriV2Action(Seat.a, 3)), throwsA(isA<IllegalAction>()));
  });

  test('the AI plays for either seat (hints for A, guide for B)', () {
    final r = CtyriTable();
    var s = r.init(cfg, 7);
    final a = r.aiAction(s, Seat.a, 5, seatAiPrng(7, Seat.a));
    expect(r.legalActions(s, Seat.a), contains(a));
    s = r.apply(s, a);
    final b = r.aiAction(s, Seat.b, 5, seatAiPrng(7, Seat.b));
    expect(r.legalActions(s, Seat.b), contains(b));
    expect(() => r.aiAction(s, Seat.a, 1, seatAiPrng(7, Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('events: drop, block, threat and the winning line', () {
    final r = CtyriTable();
    // B has three in the bottom row (35..37); A blocks at 38.
    final s = at(r, {35: 'o', 36: 'o', 37: 'o', 28: 'x', 29: 'x'});
    const block = CtyriV2Action(Seat.a, 3);
    final n = r.apply(s, block);
    expect(
      [for (final e in r.events(s, block, n)) e.type],
      [GameEventType.moved, GameEventType.blocked, GameEventType.turnPassed],
    );
    expect(r.events(s, block, n).first.toJson(), {
      'type': 'moved',
      'seat': 'a',
      'pieces': [3],
      'cells': [38],
    });
    // A gets three in a row on 28..30 with 31 open above 38: a new threat.
    final t = at(r, {35: 'o', 36: 'o', 37: 'o', 38: 'x', 28: 'x', 29: 'x', 41: 'o', 40: 'o', 39: 'x'}, turn: 'player');
    const three = CtyriV2Action(Seat.a, 2);
    final tn = r.apply(t, three);
    final te = r.events(t, three, tn);
    expect(te.map((e) => e.type), contains(GameEventType.threatened));
    // A completes four in a row.
    final w = at(r, {35: 'x', 36: 'x', 37: 'x', 28: 'o', 29: 'o', 30: 'o'});
    const win = CtyriV2Action(Seat.a, 3);
    final end = r.apply(w, win);
    expect(r.events(w, win, end).last.toJson(), {
      'type': 'won',
      'seat': 'a',
      'cells': [35, 36, 37, 38],
    });
    expect(r.result(end)!.toJson(), {
      'winner': 'a',
      'score': {'a': (42 - 7) * 20, 'b': 0},
      'stars': 3,
      'moves': 1,
    });
  });

  test('B wins with the same score formula, A gets no stars', () {
    final r = CtyriTable();
    final s = at(r, {35: 'o', 28: 'o', 21: 'o', 36: 'x', 37: 'x', 39: 'x'}, turn: 'ai');
    final n = r.apply(s, const CtyriV2Action(Seat.b, 0));
    expect(r.result(n)!.toJson(), {
      'winner': 'b',
      'score': {'a': 0, 'b': (42 - 7) * 20},
      'stars': 0,
      'moves': 0,
    });
  });

  test('view has nothing hidden; explain names wins, blocks, risks and threats', () {
    final r = CtyriTable();
    final s = at(r, {35: 'x', 36: 'x', 37: 'x', 28: 'o', 29: 'o', 30: 'o'});
    expect(r.view(s, Seat.b), r.stateToJson(s));
    expect(r.explain(s, const CtyriV2Action(Seat.a, 3)), HintReason.score);
    final b = at(r, {35: 'o', 36: 'o', 37: 'o', 41: 'x'});
    expect(r.explain(b, const CtyriV2Action(Seat.a, 3)), HintReason.block);
    // B waits on 31 (three on 28..30 over a full bottom row); filling 38 under it is a risk.
    final k = at(r, {28: 'o', 29: 'o', 30: 'o', 35: 'x', 36: 'x', 37: 'o', 39: 'x', 40: 'o'}, turn: 'player');
    expect(r.explain(k, const CtyriV2Action(Seat.a, 3)), HintReason.risk);
  });

  test('session: drop, undo and the winning line', () {
    final g = CtyriSession(config: CtyriConfig.fromJson(cfg), seed: 3);
    expect(g.drop(3)!.first.type, GameEventType.moved);
    expect(g.lastCell, 38);
    expect(g.toMove, Seat.b);
    g.undoFor(Seat.a);
    expect(g.toMove, Seat.a);
    expect(g.canUndo, isFalse);
    for (final c in [0, 6, 1, 6, 2, 5]) {
      g.drop(c);
    }
    g.drop(3);
    expect(g.result!.winner, Seat.a);
    expect(g.line, [35, 36, 37, 38]);
    expect(g.drop(4), isNull);
  });

  test('rules, adapter and session import no Flutter (R6)', () {
    for (final f in ['rules.dart', 'table_rules.dart', 'session.dart']) {
      final src = File('lib/src/$f').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
