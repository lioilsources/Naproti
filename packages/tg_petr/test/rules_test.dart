import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_petr/tg_petr.dart';

final rules = PetrRules();

PetrState deal({int pairs = 8, int seed = 7}) => rules.init({'pairs': pairs}, seed);

/// A running state with the given hands; [turn] draws from the other.
PetrState at(List<int> a, List<int> b, {Seat turn = Seat.a, Seat? knows}) => PetrState(
  config: const PetrConfig(),
  handA: a,
  handB: b,
  discardsA: const [],
  discardsB: const [],
  turn: turn,
  draws: 0,
  shuffledA: false,
  shuffledB: false,
  knows: knows,
  over: false,
  winner: null,
  rng: 12345,
);

void expectNoPairs(List<int> hand) {
  final rest = hand.where((c) => c != petrPeter).toList();
  expect(rest.toSet().length, rest.length);
}

void main() {
  test('the deal: every picture twice plus one Peter, pairs already discarded, A draws first', () {
    for (var seed = 1; seed < 40; seed++) {
      final s = deal(seed: seed);
      final all = [...s.handA, ...s.handB, ...s.discardsA, ...s.discardsA, ...s.discardsB, ...s.discardsB];
      expect(all.length, 8 * 2 + 1);
      expect(all.where((c) => c == petrPeter), hasLength(1));
      final counts = <int, int>{};
      for (final c in all.where((c) => c != petrPeter)) {
        counts[c] = (counts[c] ?? 0) + 1;
      }
      expect(counts.values.every((n) => n == 2), isTrue);
      expectNoPairs(s.handA);
      expectNoPairs(s.handB);
      expect(s.turn, Seat.a);
    }
    expect(() => deal(pairs: 1), throwsArgumentError);
    expect(() => deal(pairs: 18), throwsArgumentError);
  });

  test('a drawn card goes to the end of the hand; a pair is discarded on its own', () {
    final s0 = at([1, 2], [3, 2, petrPeter]);
    final a = PetrAction.draw(Seat.a, 1);
    final s1 = rules.apply(s0, a);
    expect(s1.handA, [1]);
    expect(s1.discardsA, [2]);
    expect(s1.handB, [3, petrPeter]);
    expect(s1.turn, Seat.b);
    expect(rules.events(s0, a, s1).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.matched,
      GameEventType.turnPassed,
    ]);
    final s2 = rules.apply(s1, PetrAction.draw(Seat.b, 0));
    expect(s2.handB, [3, petrPeter, 1]);
    expect(() => rules.apply(s2, PetrAction.draw(Seat.b, 0)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s2, PetrAction.draw(Seat.a, 3)), throwsA(isA<IllegalAction>()));
  });

  test('drawing Peter: the giver knows where it is until the drawer shuffles', () {
    final s0 = at([1, 3], [3, petrPeter, 5]);
    final s1 = rules.apply(s0, PetrAction.draw(Seat.a, 1));
    expect(s1.handA, [1, 3, petrPeter]);
    expect(s1.knows, Seat.b);
    expect(rules.events(s0, PetrAction.draw(Seat.a, 1), s1).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.missed,
      GameEventType.turnPassed,
    ]);
    expect(rules.view(s1, Seat.b)['peterAt'], 2);
    expect(rules.view(s1, Seat.a)['peterAt'], -1);
    // A shuffles while B is to draw; once only until the next draw
    expect(rules.legalActions(s1, Seat.a), [const PetrAction.shuffle(Seat.a)]);
    final s2 = rules.apply(s1, const PetrAction.shuffle(Seat.a));
    expect(s2.knows, isNull);
    expect(s2.turn, Seat.b);
    expect(s2.handA.toSet(), {1, 3, petrPeter});
    expect(s2.rng, isNot(s1.rng));
    expect(() => rules.apply(s2, const PetrAction.shuffle(Seat.a)), throwsA(isA<IllegalAction>()));
    final s3 = rules.apply(s2, PetrAction.draw(Seat.b, 0));
    expect(s3.shuffledA, isFalse);
  });

  test('the game ends when a hand is empty; the Peter holder loses', () {
    final s0 = at([2], [2, petrPeter]);
    final s1 = rules.apply(s0, PetrAction.draw(Seat.a, 0));
    expect(s1.over, isTrue);
    expect(s1.winner, Seat.a);
    final r = rules.result(s1)!;
    expect(r.toJson(), {
      'winner': 'a',
      'score': {'a': 1, 'b': 0},
      'stars': 3,
      'pairs': {'a': 1, 'b': 0},
      'draws': 1,
    });
    expect(rules.events(s0, PetrAction.draw(Seat.a, 0), s1).last.type, GameEventType.won);
    expect(rules.legalActions(s1, Seat.b), isEmpty);
    final t = rules.apply(at([1], [1, petrPeter]), const PetrAction.timeout());
    expect(rules.result(t)!.winner, isNull);
    expect(rules.result(t)!.stars, 1);
  });

  test('view hides the other hand: only its count, never identities or the rng', () {
    for (var seed = 1; seed < 20; seed++) {
      final s = deal(seed: seed);
      for (final seat in Seat.values) {
        final v = rules.view(s, seat);
        final hands = v['hands'] as Map;
        expect(hands[seat.id], s.hand(seat));
        expect(hands[seat.other.id], List.filled(s.hand(seat.other).length, -1));
        expect(v.containsKey('rng'), isFalse);
      }
      final pub = rules.view(s, null)['hands'] as Map;
      expect((pub['a'] as List).every((c) => c == -1), isTrue);
      expect((pub['b'] as List).every((c) => c == -1), isTrue);
    }
  });

  test('the AI decides from its view only: hidden swaps in the other hand change nothing', () {
    final s = at([1, 4], [2, 3, petrPeter, 5, 6], knows: Seat.a);
    final swapped = at([1, 4], [6, 5, petrPeter, 3, 2], knows: Seat.a);
    expect(rules.view(s, Seat.a), rules.view(swapped, Seat.a));
    for (var level = 1; level <= 5; level++) {
      for (var k = 1; k < 30; k++) {
        expect(rules.aiAction(s, Seat.a, level, Prng(k)), rules.aiAction(swapped, Seat.a, level, Prng(k)));
      }
    }
  });

  test('level 5 avoids the Peter it gave away; hints call it safe or risk', () {
    final s = at([1, 4], [2, 3, petrPeter, 5, 6], knows: Seat.a);
    for (var k = 1; k < 50; k++) {
      expect(rules.aiAction(s, Seat.a, 5, Prng(k)).card, isNot(2));
    }
    expect(rules.explain(s, PetrAction.draw(Seat.a, 0)), HintReason.safe);
    expect(rules.explain(s, PetrAction.draw(Seat.a, 2)), HintReason.risk);
    expect(rules.explain(at([1], [2, petrPeter]), PetrAction.draw(Seat.a, 0)), HintReason.generic);
  });

  test('the AI reshuffles a known Peter from level 2; not to move it shuffles', () {
    final s = at([1, 3, petrPeter], [3, 5], turn: Seat.b, knows: Seat.b);
    expect(rules.aiWantsShuffle(s, Seat.a, 1), isFalse);
    expect(rules.aiWantsShuffle(s, Seat.a, 2), isTrue);
    expect(rules.aiWantsShuffle(s, Seat.b, 5), isFalse);
    expect(rules.aiAction(s, Seat.a, 2, Prng(1)), const PetrAction.shuffle(Seat.a));
  });

  test('AI against AI always finishes on every level', () {
    for (var level = 1; level <= 5; level++) {
      for (var seed = 1; seed <= 30; seed++) {
        var s = deal(seed: seed * 13 + level);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
        var guard = 0;
        while (!s.over) {
          if (rules.aiWantsShuffle(s, s.holder, level)) {
            s = rules.apply(s, rules.aiAction(s, s.holder, level, ai[s.holder]!));
          }
          final seat = rules.toMove(s)!;
          s = rules.apply(s, rules.aiAction(s, seat, level, ai[seat]!));
          expect(++guard, lessThan(500));
        }
        expect([...s.handA, ...s.handB], [petrPeter]);
        expect(s.hand(s.winner!), isEmpty);
      }
    }
  });

  test('actions round-trip through JSON', () {
    for (final a in [PetrAction.draw(Seat.b, 3), const PetrAction.shuffle(Seat.a), const PetrAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
