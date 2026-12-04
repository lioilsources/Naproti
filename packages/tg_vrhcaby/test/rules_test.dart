import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_vrhcaby/tg_vrhcaby.dart';

final rules = VrhcabyRules();

/// A state with [points] (index → +A / −B), already rolled [dice], [turn] to move.
VrhcabyState at(
  Map<int, int> points, {
  List<int> dice = const [],
  Seat turn = Seat.a,
  int barA = 0,
  int barB = 0,
  int offA = 0,
  int offB = 0,
}) {
  final p = List.filled(24, 0);
  points.forEach((i, n) => p[i] = n);
  return VrhcabyState(
    config: const VrhcabyConfig(),
    pos: Pos(p, barA, barB, offA, offB),
    dice: dice,
    rolled: dice.length > 2 ? [dice[0], dice[0]] : dice,
    turn: turn,
    turns: 0,
    over: false,
    winner: null,
    rng: 1,
  );
}

List<(int, int, int)> moves(VrhcabyState s) => [for (final a in rules.legalActions(s, s.turn)) (a.from, a.to, a.die)];

void main() {
  test('start: 15 checkers each (8 in junior), mirrored, 167 pips; A rolls first', () {
    final s = rules.init(const {}, 1);
    expect(s.pos.left(Seat.a), 15);
    expect(s.pos.left(Seat.b), 15);
    expect(s.pos.pips(Seat.a), 167);
    expect(s.pos.pips(Seat.b), 167);
    expect(rules.legalActions(s, Seat.a), [const VrhcabyAction.roll(Seat.a)]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    final j = rules.init(const {'junior': true}, 1);
    expect(j.pos.left(Seat.a), 8);
    expect(j.pos.left(Seat.b), 8);
    expect(j.pos.pips(Seat.a), j.pos.pips(Seat.b));
  });

  test('a roll takes two values from the state rng; doubles give four moves', () {
    final s = rules.init(const {}, 48); // the first roll of seed 48 is 6-6
    final r = rules.apply(s, const VrhcabyAction.roll(Seat.a));
    expect(r.rolled, [6, 6]);
    expect(r.dice, [6, 6, 6, 6]);
    expect(r.rng, isNot(s.rng));
    expect(rules.events(s, const VrhcabyAction.roll(Seat.a), r).first.detail, 'special');
    var t = r;
    for (final (f, to) in [(23, 17), (23, 17), (12, 6), (12, 6)]) {
      expect(t.turn, Seat.a);
      t = rules.apply(t, VrhcabyAction.move(Seat.a, f, to, 6));
    }
    expect(t.turn, Seat.b);
    expect(t.dice, isEmpty);
    expect(t.turns, 1);
  });

  test('a checker on the bar must enter first; a blot is hit, a made point blocks', () {
    final s = at({5: 14, 0: -12, 18: -2, 20: -1}, barA: 1, dice: [6, 4]);
    expect(moves(s), [(24, 20, 4)]); // 6 would enter on 18, two B checkers stand there
    const enter = VrhcabyAction.move(Seat.a, 24, 20, 4);
    final next = rules.apply(s, enter);
    expect(next.pos.barB, 1);
    expect(next.pos.points[20], 1);
    expect(rules.events(s, enter, next).map((e) => e.type), [GameEventType.moved, GameEventType.captured]);
    expect(rules.explain(s, enter), HintReason.capture);
    expect(() => rules.apply(s, const VrhcabyAction.move(Seat.a, 5, 1, 4)), throwsA(isA<IllegalAction>()));
  });

  test('both dice must be used when possible', () {
    final s = at({9: 1, 14: 1, 3: -2, 8: -2, 12: -2}, dice: [4, 2], offA: 13);
    // 9→5 with the 4 leaves the 2 unplayable, so it is not allowed.
    expect(moves(s), [(9, 7, 2), (14, 10, 4)]);
  });

  test('when only one die can be used, it must be the larger one', () {
    final s = at({12: 1, 1: -2, 20: -13}, dice: [6, 5], offA: 14);
    expect(moves(s), [(12, 6, 6)]);
    final next = rules.apply(s, const VrhcabyAction.move(Seat.a, 12, 6, 6));
    expect(next.turn, Seat.b);
    expect(() => rules.apply(s, const VrhcabyAction.move(Seat.a, 12, 7, 5)), throwsA(isA<IllegalAction>()));
  });

  test('bearing off: only with everything home; a larger die only from the farthest point', () {
    final home = Pos(
      List.filled(24, 0)
        ..[1] = 2
        ..[4] = 1,
      0,
      0,
      12,
      0,
    );
    expect(home.steps(Seat.a, 6).map((s) => (s.from, s.to)), [(4, vrhcabyOff)]);
    expect(home.steps(Seat.a, 5).map((s) => (s.from, s.to)), [(4, vrhcabyOff)]);
    expect(home.steps(Seat.a, 2).map((s) => (s.from, s.to)), [(1, vrhcabyOff), (4, 2)]);
    final notHome = Pos(
      List.filled(24, 0)
        ..[0] = 1
        ..[6] = 1,
      0,
      0,
      13,
      0,
    );
    expect(notHome.steps(Seat.a, 1).map((s) => (s.from, s.to)), [(6, 5)]);
    // B bears off upwards from its home 18–23.
    final b = Pos(
      List.filled(24, 0)
        ..[22] = -1
        ..[19] = -1,
      0,
      0,
      0,
      13,
    );
    expect(b.steps(Seat.b, 6).map((s) => (s.from, s.to)), [(19, vrhcabyOff)]);
  });

  test('the last checker off wins; a gammon gives 3 stars', () {
    final s = at({0: 1, 3: 1, 12: -15}, dice: [6, 4], offA: 13);
    expect(moves(s), [(3, vrhcabyOff, 4), (3, vrhcabyOff, 6)]);
    final one = rules.apply(s, const VrhcabyAction.move(Seat.a, 3, vrhcabyOff, 4));
    expect(rules.events(s, const VrhcabyAction.move(Seat.a, 3, vrhcabyOff, 4), one).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.scored,
      GameEventType.nearWin,
    ]);
    final won = rules.apply(one, const VrhcabyAction.move(Seat.a, 0, vrhcabyOff, 6));
    expect(won.over, isTrue);
    expect(won.winner, Seat.a);
    expect(rules.result(won)!.stars, 3);
    expect(rules.result(won)!.scoreA, 15);
    expect(rules.toMove(won), isNull);
  });

  test('a roll without a legal move passes the turn', () {
    final s = at({5: 14, 0: -3, 18: -2, 19: -2, 20: -2, 21: -2, 22: -2, 23: -2}, barA: 1);
    const roll = VrhcabyAction.roll(Seat.a);
    final next = rules.apply(s, roll);
    expect(next.turn, Seat.b);
    expect(next.dice, isEmpty);
    expect(next.rolled, hasLength(2));
    expect(rules.events(s, roll, next).map((e) => e.type), [
      GameEventType.rolled,
      GameEventType.blocked,
      GameEventType.turnPassed,
    ]);
  });

  test('timeout: the lower pip count wins', () {
    final s = at({0: 2, 12: -2});
    final end = rules.apply(s, const VrhcabyAction.timeout());
    expect(end.winner, Seat.a);
    expect(rules.result(end)!.stars, 2);
    final even = rules.apply(rules.init(const {}, 1), const VrhcabyAction.timeout());
    expect(rules.result(even)!.toJson()['winner'], 'draw');
  });

  test('AI against AI always finishes with legal moves; level 5 beats level 1', () {
    var strong = 0;
    for (var seed = 1; seed <= 6; seed++) {
      var s = rules.init(const {'junior': true}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
        expect(++guard, lessThan(1000));
      }
      if (s.winner == Seat.a) strong++;
    }
    expect(strong, greaterThanOrEqualTo(4));
  });

  test('JSON round trip and the view without rng', () {
    final s = rules.apply(rules.init(const {}, 3), const VrhcabyAction.roll(Seat.a));
    for (final a in rules.legalActions(s, Seat.a)) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
    expect(rules.view(s, Seat.b).containsKey('rng'), isFalse);
    expect(rules.view(s, null)['dice'], s.dice);
  });

  test('rules.dart, board.dart and ai.dart import neither Flutter nor dart:ui', () {
    for (final f in ['rules', 'board', 'ai']) {
      final src = File('lib/src/$f.dart').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
