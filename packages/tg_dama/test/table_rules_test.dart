import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_dama/tg_dama.dart';

const cfg = {
  'aiDepth': [1, 2, 3, 4, 5],
  'aiErrorPct': [35, 20, 10, 5, 0],
  'quietLimit': 50,
  'fastPlies': 80,
};

DamaV2State at(DamaTable r, Map<int, String> pieces, {String turn = 'player'}) {
  final s = r.init(cfg, 1);
  return DamaV2State(
    DamaState(
      board: [for (var i = 0; i < 32; i++) pieces[i] ?? '.'].join(),
      turn: turn,
      plies: 0,
      quiet: 0,
      over: false,
      winner: '',
      byMaterial: false,
      rng: s.inner.rng,
    ),
  );
}

void main() {
  test('seat A starts at the bottom, B has no moves out of turn', () {
    final r = DamaTable();
    final s = r.init(cfg, 42);
    expect(s.board, 'bbbbbbbbbbbb........aaaaaaaaaaaa');
    expect(r.toMove(s), Seat.a);
    expect(r.legalActions(s, Seat.a), hasLength(7));
    expect(r.legalActions(s, Seat.b), isEmpty);
  });

  test('the AI plays for either seat (hints for A, guide for B)', () {
    final r = DamaTable();
    var s = r.init(cfg, 7);
    final a = r.aiAction(s, Seat.a, 5, seatAiPrng(7, Seat.a));
    expect(r.legalActions(s, Seat.a), contains(a));
    s = r.apply(s, a);
    final b = r.aiAction(s, Seat.b, 5, seatAiPrng(7, Seat.b));
    expect(r.legalActions(s, Seat.b), contains(b));
    expect(() => r.aiAction(s, Seat.a, 1, seatAiPrng(7, Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('events: capture, promotion, near win and the end', () {
    final r = DamaTable();
    final s = at(r, {9: 'w', 5: 'b', 12: 'b', 13: 'b'});
    const a = DamaV2Action(Seat.a, [9, 0]);
    final n = r.apply(s, a);
    final types = [for (final e in r.events(s, a, n)) e.type];
    expect(types, [
      GameEventType.moved,
      GameEventType.captured,
      GameEventType.promoted,
      GameEventType.nearWin,
      GameEventType.turnPassed,
    ]);
    expect(r.events(s, a, n)[1].cells, [5]);
    final w = at(r, {9: 'w', 5: 'b'});
    final end = r.apply(w, a);
    expect(r.events(w, a, end).last.toJson(), {'type': 'won', 'seat': 'a'});
    expect(r.result(end)!.toJson(), {
      'winner': 'a',
      'score': {'a': 1200, 'b': 1100},
      'stars': 3,
      'byMaterial': false,
      'plies': 1,
    });
  });

  test('view has nothing hidden; explain names captures and risky squares', () {
    final r = DamaTable();
    final s = at(r, {21: 'w', 28: 'w', 17: 'b', 0: 'b'});
    expect(r.view(s, Seat.b), r.stateToJson(s));
    expect(r.explain(s, const DamaV2Action(Seat.a, [21, 14])), HintReason.capture);
    final t = at(r, {22: 'w', 13: 'b', 0: 'b'});
    expect(r.explain(t, const DamaV2Action(Seat.a, [22, 17])), HintReason.risk);
  });

  test('session: a tap picks a piece, the second tap completes a multi-jump path', () {
    final g = DamaSession(config: DamaConfig.fromJson(cfg), seed: 3);
    expect(g.tap(21), isNull);
    expect(g.partial, [21]);
    expect(g.targets, {16, 17});
    final ev = g.tap(17);
    expect(ev!.first.type, GameEventType.moved);
    expect(g.toMove, Seat.b);
    g.undoFor(Seat.a);
    expect(g.toMove, Seat.a);
    expect(g.canUndo, isFalse);
  });

  test('rules, adapter and session import no Flutter (R6)', () {
    for (final f in ['rules.dart', 'table_rules.dart', 'session.dart']) {
      final src = File('lib/src/$f').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
