import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_mlyn/tg_mlyn.dart';

const cfg = {
  'aiDepth': [1, 2, 2, 3, 4],
  'aiErrorPct': [35, 20, 10, 5, 0],
  'quietLimit': 50,
  'flying': true,
  'star3Pieces': 6,
};

/// A position with GTT stones (`w` seat A, `b` seat B) and hands.
MlynV2State at(MlynTable r, Map<int, String> stones, {String turn = 'player', int handA = 0, int handB = 0}) {
  final s = r.init(cfg, 1);
  return MlynV2State(
    MlynState(
      board: [for (var i = 0; i < 24; i++) stones[i] ?? '.'].join(),
      handPlayer: handA,
      handAi: handB,
      turn: turn,
      plies: 0,
      quiet: 0,
      over: false,
      winner: '',
      byPieces: false,
      rng: s.inner.rng,
    ),
  );
}

void main() {
  test('seat A starts placing on an empty board, B has no moves out of turn', () {
    final r = MlynTable();
    final s = r.init(cfg, 42);
    expect(s.board, '.' * 24);
    expect(s.toJson()['hand'], {'a': 9, 'b': 9});
    expect(r.toMove(s), Seat.a);
    expect(r.legalActions(s, Seat.a), hasLength(24));
    expect(r.legalActions(s, Seat.a).first, const MlynV2Action(Seat.a, -1, 0, -1));
    expect(r.legalActions(s, Seat.b), isEmpty);
  });

  test('the AI plays for either seat (hints for A, guide for B)', () {
    final r = MlynTable();
    var s = r.init(cfg, 7);
    final a = r.aiAction(s, Seat.a, 5, seatAiPrng(7, Seat.a));
    expect(r.legalActions(s, Seat.a), contains(a));
    s = r.apply(s, a);
    final b = r.aiAction(s, Seat.b, 5, seatAiPrng(7, Seat.b));
    expect(r.legalActions(s, Seat.b), contains(b));
    expect(() => r.aiAction(s, Seat.a, 1, seatAiPrng(7, Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('events: a placement closing a mill scores and captures', () {
    final r = MlynTable();
    final s = at(r, {0: 'w', 1: 'w', 9: 'b', 10: 'b', 4: 'b'}, handA: 3, handB: 3);
    const a = MlynV2Action(Seat.a, -1, 2, 9);
    final n = r.apply(s, a);
    final ev = r.events(s, a, n);
    expect(
      [for (final e in ev) e.type],
      [GameEventType.moved, GameEventType.scored, GameEventType.captured, GameEventType.turnPassed],
    );
    expect(ev[0].toJson()['detail'], 'place');
    expect(ev[1].cells, [0, 1, 2]);
    expect(ev[2].cells, [9]);
    expect(n.hand(Seat.a), 2);
  });

  test('events: near win, then the win when B drops under three stones', () {
    final r = MlynTable();
    final s = at(r, {0: 'w', 1: 'w', 9: 'w', 10: 'b', 4: 'b', 20: 'b'}, handA: 1, handB: 1);
    const a = MlynV2Action(Seat.a, -1, 2, 10);
    final n = r.apply(s, a);
    expect([for (final e in r.events(s, a, n)) e.type], contains(GameEventType.nearWin));
    final w = at(r, {0: 'w', 1: 'w', 14: 'w', 9: 'b', 10: 'b', 20: 'b'});
    const slide = MlynV2Action(Seat.a, 14, 2, 9);
    final end = r.apply(w, slide);
    final ev = r.events(w, slide, end);
    expect(ev.first.toJson()['detail'], 'slide');
    expect(ev.last.toJson(), {'type': 'won', 'seat': 'a'});
    expect(r.result(end)!.toJson(), {
      'winner': 'a',
      'score': {'a': 700, 'b': 600},
      'stars': 2,
      'byPieces': false,
      'plies': 1,
    });
  });

  test('timeout gives only won or draw', () {
    final r = MlynTable();
    final s = r.init(cfg, 3);
    const t = MlynV2Action.timeout();
    final n = r.apply(s, t);
    expect([for (final e in r.events(s, t, n)) e.type], [GameEventType.draw]);
    expect(r.result(n)!.winner, isNull);
  });

  test('view has nothing hidden; explain names capture, block, risk and threat', () {
    final r = MlynTable();
    final s = at(r, {0: 'w', 1: 'w', 9: 'b', 10: 'b'}, handA: 5, handB: 5);
    expect(r.view(s, Seat.b), r.stateToJson(s));
    expect(r.explain(s, const MlynV2Action(Seat.a, -1, 2, 9)), HintReason.capture);
    expect(r.explain(s, const MlynV2Action(Seat.a, -1, 11, -1)), HintReason.block);
    expect(r.explain(s, const MlynV2Action(Seat.a, -1, 23, -1)), HintReason.risk);
    final q = at(r, {0: 'w', 20: 'b'}, handA: 5, handB: 5);
    expect(r.explain(q, const MlynV2Action(Seat.a, -1, 1, -1)), HintReason.threat);
  });

  test('session: placement by one tap, a mill waits for the stone to take', () {
    final g = MlynSession(config: MlynConfig.fromJson(cfg), seed: 3);
    expect(g.placing, isTrue);
    expect(g.tap(0)!.first.type, GameEventType.moved);
    expect(g.toMove, Seat.b);
    g.play(const MlynV2Action(Seat.b, -1, 9, -1));
    g.tap(1);
    g.play(const MlynV2Action(Seat.b, -1, 10, -1));
    expect(g.tap(2), isNull);
    expect(g.removing, isTrue);
    expect(g.targets, {9, 10});
    expect(g.shownBoard[2], 'a');
    expect(g.tap(5), isNull);
    final ev = g.tap(10)!;
    expect(ev.map((e) => e.type), contains(GameEventType.captured));
    expect(g.state.board[10], '.');
    g.undoFor(Seat.a);
    expect(g.toMove, Seat.a);
    expect(g.state.board[2], '.');
  });

  test('rules, adapter and session import no Flutter (R6)', () {
    for (final f in ['rules.dart', 'table_rules.dart', 'session.dart']) {
      final src = File('lib/src/$f').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
