import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_placacka/tg_placacka.dart';

final rules = PlacackaRules();

/// A state with the given stacks (index 0 = top) and pile (last = top); B flipped every pile card.
PlacackaState at(List<int> a, List<int> b, {List<int> pile = const [], Seat turn = Seat.a}) => PlacackaState(
  config: const PlacackaConfig(),
  stackA: a,
  stackB: b,
  pile: pile,
  pileBy: [for (final _ in pile) Seat.b],
  turn: turn,
  takesA: 0,
  takesB: 0,
  falsesA: 0,
  falsesB: 0,
  flips: pile.length,
  over: false,
  winner: null,
  rng: 1,
);

List<GameEventType> types(PlacackaState s, PlacackaAction a) => [
  for (final e in rules.events(s, a, rules.apply(s, a))) e.type,
];

void main() {
  test('the deal: every picture copies times, alternately to A and B, A flips first', () {
    final s = rules.init(const {'pictures': 8, 'copies': 4}, 9);
    expect(s.stackA.length, 16);
    expect(s.stackB.length, 16);
    final counts = <int, int>{};
    for (final p in [...s.stackA, ...s.stackB]) {
      counts[p] = (counts[p] ?? 0) + 1;
    }
    expect(counts, {for (var p = 0; p < 8; p++) p: 4});
    expect(s.turn, Seat.a);
    expect(rules.toMove(s), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
    expect(() => rules.init(const {'pictures': 11}, 1), throwsArgumentError);
    expect(() => rules.init(const {'pictures': 3, 'copies': 3}, 1), throwsArgumentError);
  });

  test('flip moves the top card to the pile and passes the flip; only the seat on turn flips', () {
    final s0 = at([1, 2], [3, 4]);
    expect(rules.legalActions(s0, Seat.a), [const PlacackaAction.flip(Seat.a)]);
    expect(rules.legalActions(s0, Seat.b), isEmpty);
    expect(() => rules.apply(s0, const PlacackaAction.flip(Seat.b)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s0, const PlacackaAction.slap(Seat.b)), throwsA(isA<IllegalAction>()));
    final s1 = rules.apply(s0, const PlacackaAction.flip(Seat.a));
    expect(s1.stackA, [2]);
    expect(s1.pile, [1]);
    expect(s1.pileBy, [Seat.a]);
    expect(s1.turn, Seat.b);
    final ev = rules.events(s0, const PlacackaAction.flip(Seat.a), s1);
    expect(ev.single.type, GameEventType.moved);
    expect(ev.single.pieces, [1]);
    expect(rules.legalActions(s1, Seat.a), [const PlacackaAction.slap(Seat.a)]);
  });

  test('a slap on a match takes the whole pile under the stack; the flip turn stays', () {
    final s0 = at([1], [3, 4], pile: [0, 2, 2], turn: Seat.b);
    final a = const PlacackaAction.slap(Seat.a);
    final s1 = rules.apply(s0, a);
    expect(s1.stackA, [1, 0, 2, 2]);
    expect(s1.pile, isEmpty);
    expect(s1.pileBy, isEmpty);
    expect(s1.takesA, 1);
    expect(s1.turn, Seat.b);
    expect(s1.over, isFalse);
    final ev = rules.events(s0, a, s1);
    expect(ev.single.type, GameEventType.matched);
    expect(ev.single.detail, '3');
    // The second, later slap finds the pile gone.
    expect(rules.legalActions(s1, Seat.b), [const PlacackaAction.flip(Seat.b)]);
  });

  test('a false slap gives the top card to the opponent; without cards it only counts', () {
    final s0 = at([5, 6], [3], pile: [1, 2]);
    final a = const PlacackaAction.slap(Seat.a);
    final s1 = rules.apply(s0, a);
    expect(s1.stackA, [6]);
    expect(s1.stackB, [3, 5]);
    expect(s1.pile, [1, 2]);
    expect(s1.falsesA, 1);
    final ev = rules.events(s0, a, s1);
    expect(ev.single.type, GameEventType.mismatched);
    expect(ev.single.pieces, [5]);
    final e0 = at([], [3], pile: [1]);
    final e1 = rules.apply(e0, a);
    expect(e1.stackB, [3]);
    expect(e1.falsesA, 1);
    expect(rules.events(e0, a, e1).single.pieces, isEmpty);
  });

  test('a seat without cards may still slap back in; flipping empty means out', () {
    final s0 = at([], [7], pile: [4, 4], turn: Seat.a);
    final back = rules.apply(s0, const PlacackaAction.slap(Seat.a));
    expect(back.stackA, [4, 4]);
    expect(back.over, isFalse);
    final out = rules.apply(s0, const PlacackaAction.flip(Seat.a));
    expect(out.over, isTrue);
    expect(out.winner, Seat.b);
    expect(types(s0, const PlacackaAction.flip(Seat.a)), [GameEventType.won]);
    expect(rules.legalActions(out, Seat.b), isEmpty);
  });

  test('taking the pile while the opponent has nothing ends the game', () {
    final s0 = at([1], [], pile: [3, 3], turn: Seat.b);
    final s1 = rules.apply(s0, const PlacackaAction.slap(Seat.a));
    expect(s1.over, isTrue);
    expect(s1.winner, Seat.a);
    expect(types(s0, const PlacackaAction.slap(Seat.a)), [GameEventType.matched, GameEventType.won]);
    final r = rules.result(s1)!;
    expect(r.toJson(), {
      'winner': 'a',
      'score': {'a': 3, 'b': 0},
      'stars': 3,
      'cards': 32,
    });
  });

  test('timeout: more face-down cards wins, the pile does not count, equal is a draw', () {
    final t = const PlacackaAction.timeout();
    expect(rules.apply(at([1, 2], [3], pile: [4, 5, 6]), t).winner, Seat.a);
    final d = rules.apply(at([1], [3], pile: [4]), t);
    expect(rules.result(d)!.toJson()['winner'], 'draw');
    expect(rules.result(d)!.stars, 1);
    expect(types(at([1], [3]), t), [GameEventType.draw]);
  });

  test('AI: slaps a match by any seat, false slaps only on its own flip, else throws', () {
    final ai = Prng(1);
    expect(rules.aiAction(at([1], [2], pile: [3, 3]), Seat.b, 1, ai), const PlacackaAction.slap(Seat.b));
    expect(rules.aiAction(at([1], [2], pile: [3, 4]), Seat.a, 5, ai), const PlacackaAction.flip(Seat.a));
    expect(() => rules.aiAction(at([1], [2], pile: [3, 4]), Seat.b, 3, ai), throwsA(isA<IllegalAction>()));
    final always = PlacackaState(
      config: const PlacackaConfig(aiFalsePct: [100, 100, 100, 100, 100]),
      stackA: const [1],
      stackB: const [2],
      pile: const [3],
      pileBy: const [Seat.b],
      turn: Seat.a,
      takesA: 0,
      takesB: 0,
      falsesA: 0,
      falsesB: 0,
      flips: 1,
      over: false,
      winner: null,
      rng: 1,
    );
    expect(rules.aiAction(always, Seat.a, 1, ai), const PlacackaAction.slap(Seat.a));
  });

  test('view hides the order of face-down stacks from both seats', () {
    final s = rules.init(const {}, 4);
    for (final seat in [Seat.a, Seat.b, null]) {
      final v = rules.view(s, seat);
      expect(v['stacks'], {'a': 16, 'b': 16});
      expect(v.containsKey('rng'), isFalse);
    }
  });

  test('JSON round trip of actions', () {
    for (final a in [
      const PlacackaAction.flip(Seat.a),
      const PlacackaAction.slap(Seat.b),
      const PlacackaAction.timeout(),
    ]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
