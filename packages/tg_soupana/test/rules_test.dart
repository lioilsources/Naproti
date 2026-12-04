import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_soupana/tg_soupana.dart';

final rules = SoupanaRules();
const c = SoupanaConfig();

/// A state of the first end with [stones] on the field and [thrown] stones thrown.
SoupanaState at(List<Stone> stones, {int thrown = 0}) => rules.init(const {}, 1).copy(stones: stones, thrown: thrown);

void main() {
  test('start: empty field, A throws first, a sample of throws, any aim in range is legal', () {
    final s = rules.init(const {}, 7);
    expect(s.stones, isEmpty);
    expect(rules.toMove(s), Seat.a);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(rules.legalActions(s, Seat.a), hasLength(c.sampleAngles.length * c.samplePowers.length));
    expect(rules.isLegal(s, Seat.a, const SoupanaAction(Seat.a, 123, 61)), isTrue);
    expect(rules.isLegal(s, Seat.a, SoupanaAction(Seat.a, c.angleMax + 1, 61)), isFalse);
    expect(rules.isLegal(s, Seat.a, const SoupanaAction(Seat.a, 0, 0)), isFalse);
    expect(rules.isLegal(s, Seat.a, const SoupanaAction(Seat.a, 0, 101)), isFalse);
    expect(rules.isLegal(s, Seat.b, const SoupanaAction(Seat.b, 0, 60)), isFalse);
    expect(() => rules.apply(s, const SoupanaAction(Seat.b, 0, 60)), throwsA(isA<IllegalAction>()));
  });

  test('a straight draw stops in the target; a weak one stays short and goes off', () {
    final s = rules.init(const {}, 1);
    final p = drawPower(c, c.startY);
    final next = rules.apply(s, SoupanaAction(Seat.a, 0, p));
    expect(next.stones, hasLength(1));
    expect(inHouse(c, next.stones.single), isTrue);
    expect(next.turn, Seat.b);
    final ev = rules.events(s, SoupanaAction(Seat.a, 0, p), next);
    expect(ev.first.type, GameEventType.moved);
    expect(ev.last.type, GameEventType.turnPassed);
    final short = rules.apply(s, const SoupanaAction(Seat.a, 0, 10));
    expect(short.stones, isEmpty);
    expect(rules.events(s, const SoupanaAction(Seat.a, 0, 10), short).first.type, GameEventType.missed);
  });

  test("B slides from its own edge towards A's", () {
    final s = at(const [], thrown: 1);
    expect(s.turn, Seat.b);
    final next = rules.apply(s, SoupanaAction(Seat.b, 0, drawPower(c, c.startY - 4000)));
    expect(next.stones.single.y, greaterThan(0));
    expect(next.stones.single.seat, Seat.b);
  });

  test('a hard throw knocks the other stone off', () {
    final s = at(const [Stone(0, Seat.b, 0, 0)], thrown: 1).copy(starter: Seat.b);
    expect(s.turn, Seat.a);
    const a = SoupanaAction(Seat.a, 0, 95);
    final next = rules.apply(s, a);
    expect(next.stones.where((st) => st.id == 0), isEmpty);
    final ev = rules.events(s, a, next);
    expect(ev.map((e) => e.type), contains(GameEventType.captured));
    expect(rules.explain(s, a), HintReason.capture);
  });

  test('scoring: stones closer than the best stone of the other seat', () {
    final r = c.houseR;
    final e = endScore(c, [
      const Stone(0, Seat.a, 0, 100),
      Stone(1, Seat.b, 0, r ~/ 2),
      Stone(2, Seat.a, r ~/ 4, 0),
      Stone(3, Seat.a, 0, -r + 100),
      const Stone(4, Seat.a, 0, -30000),
    ])!;
    expect(e.seat, Seat.a);
    expect(e.n, 2);
    expect(e.ids, [0, 2]);
    expect(endScore(c, [Stone(0, Seat.b, r, 0), Stone(1, Seat.b, 0, r)])!.n, 2);
    expect(endScore(c, [const Stone(0, Seat.a, 500, 0), const Stone(1, Seat.b, -500, 0)]), isNull);
    expect(endScore(c, [const Stone(0, Seat.a, 0, 15000)]), isNull);
  });

  test('a whole game: 3 ends, the scorer starts the next end, at most one extra end, legal AI throws', () {
    for (var seed = 1; seed <= 6; seed++) {
      final ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
      var s = rules.init(const {}, seed);
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, 1 + seed % 5, ai[seat]!);
        expect(rules.isLegal(s, seat, a), isTrue);
        final next = rules.apply(s, a);
        if (!next.over && next.ends.length > s.ends.length) {
          final (ea, eb) = next.ends.last;
          expect(next.starter, ea > 0 ? Seat.a : (eb > 0 ? Seat.b : s.starter.other));
          expect(next.stones, isEmpty);
        }
        s = next;
      }
      final r = rules.result(s)!;
      expect(s.ends.length, inInclusiveRange(c.rounds, c.rounds + c.extraEnds));
      expect(r.scoreA, s.ends.fold<int>(0, (t, e) => t + e.$1));
      if (s.ends.length == c.rounds) expect(r.winner, isNotNull);
    }
  });

  test('the AI is deterministic for its stream', () {
    final s = at(const [Stone(0, Seat.a, 300, 1200)], thrown: 1);
    final a1 = rules.aiAction(s, Seat.b, 3, seatAiPrng(5, Seat.b));
    final a2 = rules.aiAction(s, Seat.b, 3, seatAiPrng(5, Seat.b));
    expect(a1, a2);
    expect(() => rules.aiAction(s, Seat.a, 3, seatAiPrng(5, Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('timeout ends the game by points', () {
    final s = rules.init(const {}, 1).copy(ptsA: 2, ptsB: 1);
    final next = rules.apply(s, const SoupanaAction.timeout());
    expect(rules.result(next)!.winner, Seat.a);
    expect(rules.events(s, const SoupanaAction.timeout(), next).single.type, GameEventType.won);
    final tie = rules.apply(rules.init(const {}, 1), const SoupanaAction.timeout());
    expect(rules.result(tie)!.winner, isNull);
    expect(rules.result(tie)!.stars, 1);
  });

  test('the view hides nothing but the rng; JSON round trip of actions', () {
    final s = rules.init(const {}, 3);
    expect(rules.view(s, Seat.a).containsKey('rng'), isFalse);
    const a = SoupanaAction(Seat.a, -40, 66);
    expect(rules.actionFromJson(rules.actionToJson(a)), a);
  });

  test('rules do not import Flutter', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/slide.dart']) {
      expect(File(f).readAsStringSync().contains('package:flutter'), isFalse);
    }
  });
}
