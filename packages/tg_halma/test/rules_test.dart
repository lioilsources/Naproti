import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_halma/tg_halma.dart';

final rules = HalmaRules();

String board(int n, List<int> a, List<int> b) {
  final s = List.filled(n * n, '.');
  for (final i in a) {
    s[i] = 'a';
  }
  for (final i in b) {
    s[i] = 'b';
  }
  return s.join();
}

HalmaState at(List<int> a, List<int> b, {int n = 8, int corner = 4, int squatPlies = 60}) =>
    rules.init({'size': n, 'corner': corner, 'squatPlies': squatPlies, 'board': board(n, a, b)}, 1);

List<int> targets(HalmaState s, int from) => [
  for (final a in rules.legalActions(s, s.turn))
    if (a.from == from) a.to,
];

void main() {
  test('start: ten pieces each in opposite corner triangles, A to move; junior has six on 6 × 6', () {
    final s = rules.init(const {}, 1);
    expect(s.piecesOf(Seat.a), [32, 40, 41, 48, 49, 50, 56, 57, 58, 59]);
    expect(s.piecesOf(Seat.b), [4, 5, 6, 7, 13, 14, 15, 22, 23, 31]);
    expect(s.turn, Seat.a);
    final j = rules.init(const {'size': 6, 'corner': 3}, 1);
    expect(j.board.length, 36);
    expect(j.piecesOf(Seat.a), [18, 24, 25, 30, 31, 32]);
    expect(j.piecesOf(Seat.b), [3, 4, 5, 10, 11, 17]);
  });

  test('a lone piece steps in all eight directions', () {
    final s = at([27], [0]);
    expect(targets(s, 27), [18, 19, 20, 26, 28, 34, 35, 36]);
    expect(() => rules.apply(s, const HalmaAction(Seat.a, 27, 11)), throwsA(isA<IllegalAction>()));
  });

  test('jumps chain over any piece; the path is the shortest chain', () {
    final s = at([56], [48, 33]);
    expect(targets(s, 56), containsAll([40, 26, 57, 49]));
    expect(HalmaRules.path(s, 56, 26), [56, 40, 26]);
    const a = HalmaAction(Seat.a, 56, 26);
    final next = rules.apply(s, a);
    expect(next.board[26], 'a');
    final ev = rules.events(s, a, next);
    expect(ev.first.cells, [56, 40, 26]);
    expect(ev[1].type, GameEventType.streak);
    expect(ev[1].detail, '2');
    expect(rules.explain(s, a), HintReason.develop);
  });

  test('a piece in its goal stays in the goal', () {
    expect(targets(at([4], [63]), 4), [5, 13]);
  });

  test('filling the goal with own pieces wins', () {
    final s = at([4, 5, 6, 7, 13, 14, 15, 22, 23, 39], [27, 36]);
    const a = HalmaAction(Seat.a, 39, 31);
    expect(rules.explain(s, a), HintReason.score);
    final won = rules.apply(s, a);
    expect(won.winner, Seat.a);
    expect(rules.events(s, a, won).map((e) => e.type), [GameEventType.moved, GameEventType.scored, GameEventType.won]);
    expect(rules.result(won)!.toJson()['score'], {'a': 10, 'b': 0});
  });

  test('anti-blocking: squatters count as filled only from squatPlies on', () {
    const a = HalmaAction(Seat.a, 39, 31);
    final early = rules.apply(at([6, 7, 13, 14, 15, 22, 23, 39], [4, 5, 27, 36]), a);
    expect(early.over, isFalse);
    final late = rules.apply(at([6, 7, 13, 14, 15, 22, 23, 39], [4, 5, 27, 36], squatPlies: 1), a);
    expect(late.winner, Seat.a);
    expect(rules.result(late)!.scoreA, 8);
  });

  test('a seat without a move is skipped', () {
    final s = at([14, 18, 24, 25, 31, 32], [30], n: 6, corner: 3);
    const a = HalmaAction(Seat.a, 14, 8);
    final next = rules.apply(s, a);
    expect(next.turn, Seat.a);
    expect(rules.events(s, a, next).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.blocked,
      GameEventType.turnPassed,
    ]);
  });

  test('timeout: more own pieces in the goal wins, else a draw', () {
    final s = rules.apply(rules.init(const {}, 1), const HalmaAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    expect(rules.result(s)!.stars, 1);
    final t = rules.apply(at([7], [0]), const HalmaAction.timeout());
    expect(t.winner, Seat.a);
  });

  test('AI against AI always finishes with legal moves', () {
    for (var seed = 1; seed <= 3; seed++) {
      var s = rules.init(const {'size': 6, 'corner': 3, 'squatPlies': 36}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, seat == Seat.a ? 1 : 3, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
      }
      expect(s.plies, lessThanOrEqualTo(240));
    }
  });

  test('the strong AI beats the weak one', () {
    for (var seed = 1; seed <= 2; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      while (!s.over) {
        final seat = rules.toMove(s)!;
        s = rules.apply(s, rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!));
      }
      expect(s.winner, Seat.a);
    }
  });

  test('rules.dart and search.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/search.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
