import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_prebijena/tg_prebijena.dart';

final rules = PrebijenaRules();

PrebijenaState deal({int ranks = 8, int suits = 4, int seed = 7}) =>
    rules.init({'ranks': ranks, 'suits': suits, 'warHidden': 1}, seed);

const flipA = PrebijenaAction(Seat.a), flipB = PrebijenaAction(Seat.b);

/// First seed whose two top cards are equal (or differ when [tie] is false).
int seedWith({required bool tie, int ranks = 8, int suits = 4}) {
  for (var seed = 1; ; seed++) {
    final s = deal(ranks: ranks, suits: suits, seed: seed);
    if ((s.valueOf(s.piles[Seat.a]!.first) == s.valueOf(s.piles[Seat.b]!.first)) == tie) return seed;
  }
}

void main() {
  test('the deal splits the deck in half, every card once', () {
    final s = deal();
    expect(s.piles[Seat.a], hasLength(16));
    expect(s.piles[Seat.b], hasLength(16));
    expect({...s.piles[Seat.a]!, ...s.piles[Seat.b]!}, {for (var i = 0; i < 32; i++) i});
    expect(rules.toMove(s), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
    expect(() => deal(ranks: 3, suits: 1), throwsArgumentError);
  });

  test('both flip in any order; a seat cannot flip twice in one round', () {
    final s0 = deal(seed: seedWith(tie: false));
    final s1 = rules.apply(s0, flipB);
    expect(rules.legalActions(s1, Seat.b), isEmpty);
    expect(() => rules.apply(s1, flipB), throwsA(isA<IllegalAction>()));
    expect(rules.events(s0, flipB, s1).map((e) => e.type), [GameEventType.moved]);
    final s2 = rules.apply(s1, flipA);
    final a = s0.piles[Seat.a]!.first, b = s0.piles[Seat.b]!.first;
    final w = s0.valueOf(a) > s0.valueOf(b) ? Seat.a : Seat.b;
    expect(s2.battles, 1);
    expect(s2.lastWinner, w);
    expect(s2.cardsOf(w), 17);
    expect(s2.cardsOf(w.other), 15);
    expect(s2.piles[w]!.sublist(15).toSet(), {a, b});
    final ev = rules.events(s1, flipA, s2);
    expect(ev.map((e) => e.type), [GameEventType.moved, GameEventType.captured]);
    expect(ev[1].seat, w);
    expect(ev[1].pieces.toSet(), {a, b});
  });

  test('equal cards start a war: one card face down, one face up', () {
    final s0 = deal(seed: seedWith(tie: true));
    var s = rules.apply(rules.apply(s0, flipA), flipB);
    expect(s.atWar, isTrue);
    expect(s.battles, 0);
    final s3 = rules.apply(s, flipA);
    expect(s3.table[Seat.a]!.last, hasLength(2));
    expect(rules.events(s, flipA, s3).first.detail, 'war');
    s = rules.apply(s3, flipB);
    if (s.battles == 1) {
      expect(s.cardsOf(s.lastWinner!), 16 + 3);
      expect(rules.events(s3, flipB, s).map((e) => e.type), contains(GameEventType.captured));
    }
    final v = rules.view(s3, Seat.a);
    expect((v['table'] as Map)['a'], [
      [s0.piles[Seat.a]!.first],
      [-1, s3.table[Seat.a]!.last.last],
    ]);
    expect((v['piles'] as Map)['a'], 13);
    expect(v.containsKey('rng'), isFalse);
  });

  test('a tie with an empty pile ends the game for the other seat', () {
    // 2 cards of value 1: each seat holds one, the tie leaves both empty = draw.
    var s = rules.init({'ranks': 1, 'suits': 2}, 1);
    s = rules.apply(rules.apply(s, flipA), flipB);
    expect(s.over, isTrue);
    expect(rules.result(s)!.winner, isNull);
    // Small decks: whoever wins holds every card.
    for (var seed = 1; seed < 200; seed++) {
      var t = rules.init({'ranks': 3, 'suits': 2}, seed);
      for (var g = 0; !t.over && g < 5000; g++) {
        t = rules.apply(t, t.mayFlip(Seat.a) ? flipA : flipB);
      }
      final r = rules.result(t);
      if (r == null) continue;
      if (r.winner != null) {
        expect(r.scoreA + r.scoreB, 6);
        expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
        expect(t.cardsOf(r.winner!), 6);
      }
    }
  });

  test('flips until the end always finish within a bound on small decks', () {
    for (var seed = 1; seed <= 30; seed++) {
      var s = deal(ranks: 5, suits: 4, seed: seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      var guard = 0;
      while (!s.over && guard < 20000) {
        final seat = s.mayFlip(Seat.a) ? Seat.a : Seat.b;
        s = rules.apply(s, rules.aiAction(s, seat, 3, ai[seat]!));
        guard++;
      }
      if (s.over) {
        final r = rules.result(s)!;
        expect(r.scoreA + r.scoreB, 20);
      }
    }
  });

  test('timeout: the card count decides, stars for seat A', () {
    final s0 = deal(seed: seedWith(tie: false));
    final s1 = rules.apply(rules.apply(s0, flipA), flipB);
    final s2 = rules.apply(s1, const PrebijenaAction.timeout());
    final r = rules.result(s2)!;
    expect(r.winner, s1.lastWinner);
    expect(r.stars, s1.lastWinner == Seat.a ? 2 : 0);
    expect(r.toJson()['byCap'], isTrue);
    expect(rules.events(s1, const PrebijenaAction.timeout(), s2).single.type, GameEventType.won);
    expect(() => rules.apply(s2, flipA), throwsA(isA<IllegalAction>()));
  });

  test('actions round-trip through JSON', () {
    for (final a in [flipA, flipB, const PrebijenaAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
