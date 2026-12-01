import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_ovecky/tg_ovecky.dart';

final rules = OveckyRules();

/// A state with the given pieces; [turn] to move.
OveckyState at(List<int> sheep, int wolf, {Seat turn = Seat.a}) {
  final b = List.filled(64, '.');
  for (final s in sheep) {
    b[s] = 's';
  }
  b[wolf] = 'w';
  final s0 = rules.init(const {}, 1);
  return OveckyState(config: s0.config, board: b.join(), turn: turn, plies: 0, over: false, winner: null, rng: 0);
}

void main() {
  test('start: four sheep on the bottom row, the wolf on a dark square of the top row', () {
    for (var seed = 1; seed < 20; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.sheep, [56, 58, 60, 62]);
      expect([1, 3, 5, 7], contains(s.wolf));
      expect(s.turn, Seat.a);
    }
  });

  test('sheep go diagonally forward only, the wolf in all four directions', () {
    final s = at([58], 27);
    expect(rules.legalActions(s, Seat.a).map((a) => a.to), [49, 51]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    final w = at([58], 27, turn: Seat.b);
    expect(rules.legalActions(w, Seat.b).map((a) => a.to), [18, 20, 34, 36]);
    expect(() => rules.apply(s, const OveckyAction(Seat.a, 58, 42)), throwsA(isA<IllegalAction>()));
  });

  test('the wolf wins on the bottom row, the sheep win when it cannot move', () {
    final s = at([40, 42], 49, turn: Seat.b);
    final won = rules.apply(s, const OveckyAction(Seat.b, 49, 56));
    expect(won.over, isTrue);
    expect(won.winner, Seat.b);
    expect(rules.events(s, const OveckyAction(Seat.b, 49, 56), won).last.type, GameEventType.won);

    // Wolf in the corner 7 with one exit at 14; a sheep closes it.
    final trap = at([21, 23], 7);
    const close = OveckyAction(Seat.a, 21, 14);
    final closed = rules.apply(trap, close);
    expect(closed.over, isTrue);
    expect(closed.winner, Seat.a);
    final ev = rules.events(trap, close, closed).map((e) => e.type).toList();
    expect(ev, [GameEventType.moved, GameEventType.blocked, GameEventType.won]);
    expect(rules.explain(trap, close), HintReason.block);
  });

  test('sheep that cannot move lose', () {
    // Sheep at the top row cannot go further: after the wolf moves, they are stuck.
    final s = at([1, 3, 5, 7], 40, turn: Seat.b);
    final next = rules.apply(s, const OveckyAction(Seat.b, 40, 33));
    expect(next.over, isTrue);
    expect(next.winner, Seat.b);
  });

  test('wolf distance follows empty dark squares', () {
    expect(OveckyRules.wolfDistance(at([56, 58, 60, 62], 3).board), -1); // row 7 is full, nothing behind
    expect(OveckyRules.wolfDistance(at([42, 58, 60, 62], 3).board), greaterThan(0)); // 56 is free, via 49
    expect(OveckyRules.wolfDistance(at([40, 42, 44, 46], 3).board), -1); // a full wall
  });

  test('AI against AI always finishes, the strong wolf beats weak sheep', () {
    var wolfWins = 0;
    for (var seed = 1; seed <= 12; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, seat == Seat.a ? 1 : 5, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
        expect(++guard, lessThan(200));
      }
      if (s.winner == Seat.b) wolfWins++;
    }
    expect(wolfWins, greaterThanOrEqualTo(8));
  });

  test('strong sheep hold the wolf more often than weak sheep', () {
    int sheepWins(int sheepLevel) {
      var wins = 0;
      for (var seed = 1; seed <= 10; seed++) {
        var s = rules.init(const {}, seed);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
        while (!s.over) {
          final seat = rules.toMove(s)!;
          s = rules.apply(s, rules.aiAction(s, seat, seat == Seat.a ? sheepLevel : 2, ai[seat]!));
        }
        if (s.winner == Seat.a) wins++;
      }
      return wins;
    }

    expect(sheepWins(5), greaterThan(sheepWins(1)));
  });

  test('timeout is a draw', () {
    final s = rules.apply(rules.init(const {}, 1), const OveckyAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    expect(rules.result(s)!.stars, 1);
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
