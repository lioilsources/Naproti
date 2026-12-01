import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_pexeso/tg_pexeso.dart';

final rules = PexesoRules();

PexesoState deal({int cols = 4, int rows = 4, int seed = 7}) => rules.init({'cols': cols, 'rows': rows}, seed);

/// Two positions of the same picture and one position of another.
({int a, int b, int other}) pairIn(PexesoState s) {
  final a = 0;
  final b = s.cards.indexWhere((c) => c == s.cards[a], 1);
  final other = s.cards.indexWhere((c) => c != s.cards[a]);
  return (a: a, b: b, other: other);
}

void main() {
  test('the deal has every picture exactly twice', () {
    for (final (c, r) in [(4, 4), (4, 6), (6, 6)]) {
      final s = deal(cols: c, rows: r);
      final counts = <int, int>{};
      for (final p in s.cards) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
      expect(counts.length, c * r ~/ 2);
      expect(counts.values.every((n) => n == 2), isTrue);
      expect(s.cards.every((p) => p >= 0 && p < pexesoPictures), isTrue);
    }
    expect(() => deal(cols: 3, rows: 3), throwsArgumentError);
    expect(() => deal(cols: 6, rows: 8), throwsArgumentError);
  });

  test('a pair is taken and the seat plays again; events in order', () {
    final s0 = deal();
    final p = pairIn(s0);
    final s1 = rules.apply(s0, PexesoAction(Seat.a, p.a));
    expect(rules.events(s0, PexesoAction(Seat.a, p.a), s1).map((e) => e.type), [GameEventType.moved]);
    expect(() => rules.apply(s1, PexesoAction(Seat.a, p.a)), throwsA(isA<IllegalAction>()));
    final s2 = rules.apply(s1, PexesoAction(Seat.a, p.b));
    expect(s2.taken[p.a], Seat.a);
    expect(s2.pairsA, 1);
    expect(s2.turn, Seat.a);
    expect(s2.open, isEmpty);
    final ev = rules.events(s1, PexesoAction(Seat.a, p.b), s2);
    expect(ev.map((e) => e.type), [GameEventType.moved, GameEventType.matched]);
    expect(ev[1].cells, [p.a, p.b]);
    expect(() => rules.apply(s2, PexesoAction(Seat.a, p.a)), throwsA(isA<IllegalAction>()));
  });

  test('a mismatch passes the turn, the pair stays open until the next flip', () {
    final s0 = deal();
    final p = pairIn(s0);
    final s1 = rules.apply(s0, PexesoAction(Seat.a, p.a));
    final s2 = rules.apply(s1, PexesoAction(Seat.a, p.other));
    expect(s2.turn, Seat.b);
    expect(s2.open, [p.a, p.other]);
    expect(rules.events(s1, PexesoAction(Seat.a, p.other), s2).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.mismatched,
      GameEventType.turnPassed,
    ]);
    expect(() => rules.apply(s2, PexesoAction(Seat.a, p.b)), throwsA(isA<IllegalAction>()));
    // B may flip one of the cards that were just shown: they go back face down first
    final s3 = rules.apply(s2, PexesoAction(Seat.b, p.a));
    expect(s3.open, [p.a]);
    final s4 = rules.apply(s3, PexesoAction(Seat.b, p.b));
    expect(s4.pairsB, 1);
  });

  test('the strongest AI takes a pair it has seen; hints call it score', () {
    final s0 = deal();
    final p = pairIn(s0);
    var s = rules.apply(s0, PexesoAction(Seat.a, p.a));
    s = rules.apply(s, PexesoAction(Seat.a, p.other));
    // B has seen p.a; it flips p.b by chance only, so give it p.b by a mismatch of its own
    final otherOfB = s.cards.indexWhere((c) => c != s.cards[p.b] && c != s.cards[p.a]);
    s = rules.apply(s, PexesoAction(Seat.b, p.b));
    s = rules.apply(s, PexesoAction(Seat.b, otherOfB));
    final ai = Prng(1);
    final first = rules.aiAction(s, Seat.a, 5, ai);
    expect(first.card, p.a < p.b ? p.a : p.b);
    expect(rules.explain(s, first), HintReason.score);
    s = rules.apply(s, first);
    final second = rules.aiAction(s, Seat.a, 5, ai);
    expect(second.card, p.a < p.b ? p.b : p.a);
  });

  test('AI against AI always finishes on every size and level', () {
    for (final (c, r) in [(4, 4), (4, 6), (6, 6)]) {
      for (var level = 1; level <= 5; level++) {
        var s = deal(cols: c, rows: r, seed: level * 31 + c);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
        var guard = 0;
        while (!s.over) {
          final seat = rules.toMove(s)!;
          s = rules.apply(s, rules.aiAction(s, seat, level, ai[seat]!));
          expect(++guard, lessThan(2000));
        }
        final res = rules.result(s)!;
        expect(res.scoreA + res.scoreB, c * r ~/ 2);
      }
    }
  });

  test('perfect memory beats a forgetful player over many games', () {
    var wins = 0, games = 0;
    for (var seed = 1; seed <= 40; seed++) {
      var s = deal(cols: 4, rows: 6, seed: seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      while (!s.over) {
        final seat = rules.toMove(s)!;
        s = rules.apply(s, rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!));
      }
      games++;
      if (s.winner == Seat.a) wins++;
    }
    expect(wins / games, greaterThan(0.7));
  });

  test('view hides face-down pictures from both seats', () {
    final s0 = deal();
    final s1 = rules.apply(s0, PexesoAction(Seat.a, 3));
    for (final seat in [Seat.a, Seat.b, null]) {
      final v = rules.view(s1, seat)['cards'] as List;
      for (var i = 0; i < v.length; i++) {
        expect(v[i], i == 3 ? s1.cards[3] : -1);
      }
      expect(rules.view(s1, seat).containsKey('rng'), isFalse);
    }
  });

  test('timeout ends the game by pairs; stars for seat A', () {
    final s0 = deal();
    final p = pairIn(s0);
    var s = rules.apply(s0, PexesoAction(Seat.a, p.a));
    s = rules.apply(s, PexesoAction(Seat.a, p.b));
    s = rules.apply(s, const PexesoAction.timeout());
    final r = rules.result(s)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 2);
    expect(r.toJson()['score'], {'a': 1, 'b': 0});
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
