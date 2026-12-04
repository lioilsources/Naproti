import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kvarteto/tg_kvarteto.dart';

final rules = KvartetoRules();

/// A hand-made position (8 quartets, A to move).
KvartetoState pos(
  List<int> a,
  List<int> b,
  List<int> stock, {
  List<int> laidA = const [],
  List<int> laidB = const [],
  List<KvartetoAsk> asks = const [],
  Seat turn = Seat.a,
}) => KvartetoState(
  config: const KvartetoConfig(),
  handA: [...a]..sort(),
  handB: [...b]..sort(),
  stock: stock,
  laidA: laidA,
  laidB: laidB,
  turn: turn,
  run: 0,
  asks: asks,
  over: false,
  winner: null,
  rng: 1,
);

/// Every card exactly once across hands, stock and laid quartets.
void expectWhole(KvartetoState s) {
  final all = [
    ...s.handA,
    ...s.handB,
    ...s.stock,
    for (final q in [...s.laidA, ...s.laidB]) ...[q * 4, q * 4 + 1, q * 4 + 2, q * 4 + 3],
  ]..sort();
  expect(all, List.generate(s.config.cards, (i) => i));
}

void main() {
  test('the deal: 7 cards each, the rest in the stock, every card once', () {
    for (var seed = 1; seed <= 30; seed++) {
      final s = rules.init({}, seed);
      expectWhole(s);
      expect(s.handA.length + s.laidA.length * 4, 7);
      expect(s.stock.length, 18);
      expect(s.turn, Seat.a);
    }
    final j = rules.init({'quartets': 6, 'hand': 5}, 3);
    expectWhole(j);
    expect(j.stock.length, 14);
    expect(() => rules.init({'quartets': 2, 'hand': 4}, 1), throwsArgumentError);
  });

  test('ask only for a missing card of a quartet you hold', () {
    final s = pos([0, 1, 9], [2, 4], [30, 31]);
    expect(rules.legalActions(s, Seat.a).map((a) => a.card), [2, 3, 8, 10, 11]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(() => rules.apply(s, const KvartetoAction(Seat.a, 1)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const KvartetoAction(Seat.a, 4)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const KvartetoAction(Seat.b, 0)), throwsA(isA<IllegalAction>()));
  });

  test('a hit: the card moves over and the seat asks again; events in order', () {
    final s = pos([0, 1, 9], [2, 4], [30, 31]);
    const a = KvartetoAction(Seat.a, 2);
    final n = rules.apply(s, a);
    expect(n.handA, [0, 1, 2, 9]);
    expect(n.handB, [4]);
    expect(n.turn, Seat.a);
    expect(n.run, 1);
    expect(n.asks.single, (by: Seat.a, card: 2, got: true));
    expect(rules.events(s, a, n).map((e) => e.type), [GameEventType.moved, GameEventType.captured]);
    final n2 = rules.apply(n, const KvartetoAction(Seat.a, 3));
    expect(n2.run, 0);
    expect(n2.turn, Seat.b);
  });

  test('a miss: draw the top card, the turn passes', () {
    final s = pos([0, 1, 9], [2, 4], [30, 31]);
    const a = KvartetoAction(Seat.a, 3);
    final n = rules.apply(s, a);
    expect(n.handA, [0, 1, 9, 31]);
    expect(n.stock, [30]);
    expect(n.turn, Seat.b);
    expect(rules.events(s, a, n).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.missed,
      GameEventType.turnPassed,
    ]);
  });

  test('a full quartet is laid down by itself and scores; an empty hand draws', () {
    final s = pos([0, 1, 2], [3, 4], [30, 31], laidB: [2, 3, 4, 5, 6]);
    const a = KvartetoAction(Seat.a, 3);
    final n = rules.apply(s, a);
    expect(n.laidA, [0]);
    // A's hand ran out: it draws the top of the stock and still asks
    expect(n.handA, [31]);
    expect(n.turn, Seat.a);
    final ev = rules.events(s, a, n);
    expect(ev.map((e) => e.type), [GameEventType.moved, GameEventType.captured, GameEventType.scored]);
    expect(ev[2].pieces, [0]);
  });

  test('the game ends when all quartets are down; more quartets wins', () {
    final s = pos([28, 29, 30], [31], [], laidA: [0, 1, 2], laidB: [3, 4, 5, 6]);
    const a = KvartetoAction(Seat.a, 31);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(rules.toMove(n), isNull);
    final r = rules.result(n)!;
    expect(r.winner, null);
    expect(r.toJson()['score'], {'a': 4, 'b': 4});
    expect(r.stars, 1);
    expect(rules.events(s, a, n).last.type, GameEventType.draw);
  });

  test('timeout ends by quartets; stars for seat A', () {
    final s = pos([0], [1], [2, 3], laidA: [1, 2, 3], laidB: [4]);
    final n = rules.apply(s, const KvartetoAction.timeout());
    final r = rules.result(n)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 3);
    expect(rules.events(s, const KvartetoAction.timeout(), n).single.type, GameEventType.won);
  });

  test('view hides the other hand and the stock order', () {
    for (var seed = 1; seed <= 10; seed++) {
      final s = rules.init({}, seed);
      for (final seat in [Seat.a, Seat.b, null]) {
        final v = rules.view(s, seat);
        final hands = v['hands'] as Map;
        for (final h in Seat.values) {
          final shown = (hands[h.id] as List).cast<int>();
          expect(shown.length, s.handOf(h).length);
          if (h == seat) {
            expect(shown, s.handOf(h));
          } else {
            expect(shown.every((c) => c == -1), isTrue);
          }
        }
        expect((v['stock'] as List).every((c) => c == -1), isTrue);
        expect(v.containsKey('rng'), isFalse);
      }
    }
  });

  test('the AI uses only its view: same view, same ask', () {
    // Same A hand, same counts; B's hand and the stock differ.
    final s1 = pos([0, 1, 9], [2, 4, 12], [30, 31, 20]);
    final s2 = pos([0, 1, 9], [8, 3, 20], [30, 31, 12]);
    expect(rules.view(s1, Seat.a), rules.view(s2, Seat.a));
    for (var level = 1; level <= 5; level++) {
      for (var seed = 1; seed <= 20; seed++) {
        expect(rules.aiAction(s1, Seat.a, level, Prng(seed)), rules.aiAction(s2, Seat.a, level, Prng(seed)));
      }
    }
  });

  test('the remembering AI asks for a card it gave away; hints call it score', () {
    final s = pos([0, 1, 9], [2, 4, 12], [30, 31, 20], asks: [(by: Seat.b, card: 2, got: true)]);
    final a = rules.aiAction(s, Seat.a, 5, Prng(1));
    expect(a.card, 2);
    expect(rules.explain(s, a), HintReason.score);
    expect(rules.explain(s, const KvartetoAction(Seat.a, 3)), HintReason.generic);
  });

  test('AI against AI always finishes, every level, both sizes', () {
    for (final (q, h) in [(8, 7), (6, 5)]) {
      for (var level = 1; level <= 5; level++) {
        var s = rules.init({'quartets': q, 'hand': h}, level * 17 + q);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
        var guard = 0;
        while (!s.over) {
          final seat = rules.toMove(s)!;
          final a = rules.aiAction(s, seat, level, ai[seat]!);
          final n = rules.apply(s, a);
          rules.events(s, a, n);
          s = n;
          expectWhole(s);
          expect(++guard, lessThan(500));
        }
        final r = rules.result(s)!;
        expect(r.scoreA + r.scoreB, q);
      }
    }
  });

  test('level 5 beats level 1 more often than it loses', () {
    var wins = 0, losses = 0;
    for (var seed = 1; seed <= 300; seed++) {
      var s = rules.init({}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      while (!s.over) {
        final seat = rules.toMove(s)!;
        s = rules.apply(s, rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!));
      }
      if (s.winner == Seat.a) wins++;
      if (s.winner == Seat.b) losses++;
    }
    expect(wins, greaterThan(losses));
  });

  test('rules.dart and knowledge.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/knowledge.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
