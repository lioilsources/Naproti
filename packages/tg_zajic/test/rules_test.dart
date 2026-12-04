import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_zajic/tg_zajic.dart';

final rules = ZajicRules();

/// A state with the given pieces; [turn] to move.
ZajicState at(List<int> hounds, int hare, {Seat turn = Seat.a, int stall = 0}) {
  final b = List.filled(zajicPoints, '.');
  for (final h in hounds) {
    b[h] = 'p';
  }
  b[hare] = 'z';
  final s0 = rules.init(const {}, 1);
  return ZajicState(
    config: s0.config,
    board: b.join(),
    turn: turn,
    plies: 0,
    stall: stall,
    over: false,
    winner: null,
    rng: 0,
  );
}

void main() {
  test('the board: 11 points, lines both ways, centrally symmetric', () {
    expect(zajicAdjacency, hasLength(zajicPoints));
    for (var p = 0; p < zajicPoints; p++) {
      for (final q in zajicAdjacency[p]) {
        expect(zajicAdjacency[q], contains(p));
        expect(zajicAdjacency[10 - p], contains(10 - q));
      }
      expect(zajicRow(10 - p), 4 - zajicRow(p));
    }
  });

  test('start: hounds at seat A end, the hare in the top rows, hounds move first', () {
    for (var seed = 1; seed < 20; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.hounds, [7, 9, 10]);
      expect([0, 1, 2, 3], contains(s.hare));
      expect(s.turn, Seat.a);
      expect(s.stall, 0);
    }
  });

  test('hounds go forward or sideways only, the hare along every line', () {
    final s = at([5], 0);
    expect(rules.legalActions(s, Seat.a).map((a) => a.to), [1, 2, 3, 4, 6]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(() => rules.apply(s, const ZajicAction(Seat.a, 5, 8)), throwsA(isA<IllegalAction>()));
    final h = at([7, 9, 10], 5, turn: Seat.b);
    expect(rules.legalActions(h, Seat.b).map((a) => a.to), [1, 2, 3, 4, 6, 8]);
  });

  test('hounds win by closing the hare in', () {
    final s = at([1, 3, 5], 0);
    const close = ZajicAction(Seat.a, 5, 2);
    final next = rules.apply(s, close);
    expect(next.over, isTrue);
    expect(next.winner, Seat.a);
    expect(rules.events(s, close, next).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.blocked,
      GameEventType.won,
    ]);
    expect(rules.explain(s, close), HintReason.block);
    expect(rules.result(next)!.stars, 3);
  });

  test('the hare wins behind every hound', () {
    final s = at([1, 4, 5], 6, turn: Seat.b);
    expect(zajicHarePath(s.board).distance, 1);
    expect(rules.explain(s, const ZajicAction(Seat.b, 6, 3)), HintReason.threat); // still a way past via 6
    final next = rules.apply(s, const ZajicAction(Seat.b, 6, 9));
    expect(next.winner, Seat.b);
    expect(rules.result(next)!.stars, 0);
  });

  test('ten sideways hound moves in a row: the hare wins; a forward move resets', () {
    final s = at([4, 7, 9], 0, stall: 9);
    expect(rules.apply(s, const ZajicAction(Seat.a, 7, 8)).winner, Seat.b);
    final fwd = rules.apply(s, const ZajicAction(Seat.a, 4, 1));
    expect(fwd.over, isFalse);
    expect(fwd.stall, 0);
    final hare = rules.apply(at([4, 7, 9], 0, turn: Seat.b, stall: 5), const ZajicAction(Seat.b, 0, 2));
    expect(hare.stall, 5);
  });

  test('hounds that cannot move lose', () {
    final next = rules.apply(at([0, 1, 3], 5, turn: Seat.b), const ZajicAction(Seat.b, 5, 2));
    expect(next.over, isTrue);
    expect(next.winner, Seat.b);
  });

  test('the exact AI closes the hare in at once and never loses as hounds', () {
    expect(rules.aiAction(at([1, 3, 5], 0), Seat.a, 5, Prng(1)), const ZajicAction(Seat.a, 5, 2));
    for (var seed = 1; seed <= 4; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, 5, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
      }
      expect(s.winner, Seat.a, reason: 'seed $seed');
    }
  });

  test('every level plays legal moves and finishes; a strong hare beats weak hounds', () {
    var hareWins = 0;
    for (var seed = 1; seed <= 8; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final level = seat == Seat.a ? 1 + seed % 3 : 5;
        final a = rules.aiAction(s, seat, level, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
        expect(++guard, lessThan(300));
      }
      if (s.winner == Seat.b) hareWins++;
    }
    expect(hareWins, greaterThanOrEqualTo(6));
  });

  test('timeout is a draw', () {
    final s = rules.apply(rules.init(const {}, 1), const ZajicAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    expect(rules.result(s)!.stars, 1);
  });

  test('session: undo takes back to the seat that asks', () {
    final g = ZajicSession(config: const ZajicConfig(), seed: 4);
    g.play(const ZajicAction(Seat.a, 10, 8));
    g.play(g.aiMove(Seat.b, 2));
    expect(g.state.plies, 2);
    g.undoFor(Seat.a);
    expect(g.state.plies, 0);
    expect(g.canUndo, isFalse);
    expect(g.hint(5).action.by, Seat.a);
  });

  test('rules.dart and ai.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/ai.dart', 'lib/src/session.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
