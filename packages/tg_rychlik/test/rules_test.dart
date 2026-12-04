import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_rychlik/tg_rychlik.dart';

final rules = RychlikRules();
const config = RychlikConfig();

/// Card id of [rank] (1..10) in [color] (0..3).
int card(int rank, [int color = 0]) => color * 10 + rank - 1;

/// A hand-made state: rows, stocks, piles (bottom → top) and side piles (top = last).
RychlikState at({
  required List<int> rowA,
  required List<int> rowB,
  List<int> stockA = const [],
  List<int> stockB = const [],
  required List<int> pile0,
  required List<int> pile1,
  List<int> side0 = const [],
  List<int> side1 = const [],
  int stalls = 0,
}) => RychlikState(
  config: config,
  rows: [rowA, rowB],
  stocks: [stockA, stockB],
  piles: [pile0, pile1],
  side: [side0, side1],
  plays: const [0, 0],
  run: 0,
  runSeat: null,
  stalls: stalls,
  over: false,
  winner: null,
  rng: 12345,
);

void main() {
  test('init deals 15 cards each, one per centre pile and the rest to the side piles', () {
    final s = rules.init(const {}, 7);
    for (final seat in Seat.values) {
      expect(s.rowOf(seat), hasLength(4));
      expect(s.stockOf(seat), hasLength(11));
      expect(s.left(seat), 15);
    }
    expect(s.piles.map((p) => p.length), [1, 1]);
    expect(s.side.map((p) => p.length), [4, 4]);
    final all = [...s.rows.expand((r) => r), ...s.stocks.expand((r) => r), ...s.piles.expand((r) => r)];
    all.addAll(s.side.expand((r) => r));
    expect(all.toSet(), {for (var i = 0; i < 40; i++) i});
    expect(rules.stateToJson(rules.init(const {}, 7)), rules.stateToJson(s));
  });

  test('a card fits one higher or lower, 10 and 1 are neighbours only with wrap', () {
    expect(config.fits(card(5), card(6, 2)), isTrue);
    expect(config.fits(card(5), card(4, 1)), isTrue);
    expect(config.fits(card(5), card(5, 1)), isFalse);
    expect(config.fits(card(1), card(10)), isTrue);
    expect(config.fits(card(10), card(1)), isTrue);
    expect(const RychlikConfig(wrap: false).fits(card(10), card(1)), isFalse);
  });

  test('a play goes on the pile and the place is refilled from the own draw pile', () {
    final s = at(
      rowA: [card(6), card(9), -1, -1],
      rowB: [card(3)],
      stockA: [card(2), card(8)],
      pile0: [card(5)],
      pile1: [card(1)],
    );
    expect(rules.legalActions(s, Seat.a), [const RychlikAction.play(Seat.a, 0, 0)]);
    final n = rules.apply(s, const RychlikAction.play(Seat.a, 0, 0));
    expect(n.top(0), card(6));
    expect(n.rowOf(Seat.a), [card(2), card(9), -1, -1]);
    expect(n.stockOf(Seat.a), [card(8)]);
    expect(n.plays, [1, 0]);
    expect(rules.events(s, const RychlikAction.play(Seat.a, 0, 0), n).first.type, GameEventType.moved);
  });

  test('same pile at once: the first applied play wins, the second is refused unless it fits the new top', () {
    final s = at(
      rowA: [card(6), -1, -1, -1],
      rowB: [card(4, 1), card(5, 2), -1, -1],
      stockA: [card(9)],
      stockB: [card(9, 1)],
      pile0: [card(5)],
      pile1: [card(1)],
    );
    final n = rules.apply(s, const RychlikAction.play(Seat.a, 0, 0));
    expect(() => rules.apply(n, const RychlikAction.play(Seat.b, 0, 0)), throwsA(isA<IllegalAction>()));
    expect(rules.apply(n, const RychlikAction.play(Seat.b, 1, 0)).top(0), card(5, 2));
  });

  test('four plays in a row by one seat are a streak', () {
    var s = at(
      rowA: [card(2), card(3), card(4), card(5)],
      rowB: [card(9, 1)],
      stockA: [card(8, 1), card(8, 2), card(8, 3)],
      pile0: [card(1)],
      pile1: [card(7)],
    );
    late List<GameEvent> events;
    for (var i = 0; i < 4; i++) {
      final a = RychlikAction.play(Seat.a, i, 0);
      final n = rules.apply(s, a);
      events = rules.events(s, a, n);
      s = n;
    }
    expect(s.run, 4);
    expect(events.map((e) => e.type), contains(GameEventType.streak));
  });

  test('playing the last card wins at once', () {
    final s = at(rowA: [-1, card(2), -1, -1], rowB: [card(9)], pile0: [card(1)], pile1: [card(7)]);
    const a = RychlikAction.play(Seat.a, 1, 0);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(rules.result(n)!.winner, Seat.a);
    expect(rules.result(n)!.stars, 2);
    expect(rules.events(s, a, n).last.type, GameEventType.won);
  });

  test('flip only when stalled; each side pile turns its top onto its centre pile', () {
    final s = at(
      rowA: [card(5)],
      rowB: [card(5, 1)],
      pile0: [card(1)],
      pile1: [card(9)],
      side0: [card(2), card(3)],
      side1: [card(7)],
    );
    expect(rules.stalled(s), isTrue);
    final n = rules.apply(s, const RychlikAction.flip());
    expect(n.piles, [
      [card(1), card(3)],
      [card(9), card(7)],
    ]);
    expect(n.side, [
      [card(2)],
      <int>[],
    ]);
    expect(n.stalls, 1);
    expect(rules.events(s, const RychlikAction.flip(), n).single.detail, 'stall');
    final playable = at(rowA: [card(2)], rowB: [card(5, 1)], pile0: [card(1)], pile1: [card(9)]);
    expect(() => rules.apply(playable, const RychlikAction.flip()), throwsA(isA<IllegalAction>()));
  });

  test('empty side piles: the buried centre cards are shuffled into new side piles', () {
    final s = at(
      rowA: [card(5)],
      rowB: [card(5, 1)],
      pile0: [card(8), card(2, 1), card(1)],
      pile1: [card(3, 2), card(9)],
    );
    final n = rules.apply(s, const RychlikAction.flip());
    expect(n.piles[0].first, card(1));
    expect(n.piles[1].first, card(9));
    expect(n.piles[0].length + n.piles[1].length + n.side[0].length + n.side[1].length, 5);
    expect(n.rng, isNot(s.rng));
    expect(rules.events(s, const RychlikAction.flip(), n).first.detail, 'shuffle');
  });

  test('nothing to flip or shuffle ends by count; timeout too, equal counts draw', () {
    final s = at(rowA: [card(5)], rowB: [card(5, 1), card(5, 2)], pile0: [card(1)], pile1: [card(9)]);
    final n = rules.apply(s, const RychlikAction.flip());
    expect(n.over, isTrue);
    expect(rules.result(n)!.winner, Seat.a);
    final even = at(rowA: [card(5)], rowB: [card(5, 1)], pile0: [card(2)], pile1: [card(9)]);
    final t = rules.apply(even, const RychlikAction.timeout());
    expect(rules.result(t)!.winner, isNull);
    expect(rules.events(even, const RychlikAction.timeout(), t).single.type, GameEventType.draw);
  });

  test('max stalls in a row end the game', () {
    final s = at(rowA: [card(5)], rowB: [card(5, 1)], pile0: [card(1)], pile1: [card(9)], side0: [card(8)], stalls: 19);
    expect(rules.apply(s, const RychlikAction.flip()).over, isTrue);
  });

  test('AI: wait without a play, a play otherwise at level 5; same stream = same choice', () {
    final stuck = at(rowA: [card(5)], rowB: [card(5, 1)], pile0: [card(1)], pile1: [card(9)]);
    expect(rules.aiAction(stuck, Seat.b, 5, Prng(3)).op, RychlikOp.wait);
    // Level 5 prefers the play after which another own card still fits (chain).
    final s = at(rowA: [card(2), card(4), card(5)], rowB: [card(8, 1)], pile0: [card(3)], pile1: [card(7)]);
    final picks = {for (var seed = 1; seed < 40; seed++) rules.aiAction(s, Seat.a, 5, Prng(seed))};
    expect(picks.where((a) => a.op == RychlikOp.play).toSet(), {const RychlikAction.play(Seat.a, 1, 0)});
    expect(rules.explain(s, const RychlikAction.play(Seat.a, 1, 0)), HintReason.develop);
    final s0 = rules.init(const {}, 11);
    expect(rules.aiAction(s0, Seat.a, 1, Prng(5)), rules.aiAction(s0, Seat.a, 1, Prng(5)));
  });

  test('view shows rows and tops, never the order of face-down piles', () {
    final s = rules.init(const {}, 3);
    for (final seat in [Seat.a, Seat.b, null]) {
      final v = rules.view(s, seat);
      expect(v.containsKey('stocks'), isFalse);
      expect(v.containsKey('side'), isFalse);
      expect(v.containsKey('rng'), isFalse);
      expect(v['stockCount'], {'a': 11, 'b': 11});
      expect(v['rows'], {'a': s.rowOf(Seat.a), 'b': s.rowOf(Seat.b)});
    }
  });

  test('random AI games end and keep every card', () {
    for (var seed = 1; seed <= 30; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      for (var k = 0; k < 2000 && !s.over; k++) {
        final seat = k.isEven ? Seat.a : Seat.b;
        RychlikAction a = rules.aiAction(s, seat, 1 + seed % 5, ai[seat]!);
        if (a.op == RychlikOp.wait && rules.stalled(s)) a = const RychlikAction.flip();
        s = rules.apply(s, a);
        final cards = [...s.rows.expand((r) => r).where((c) => c >= 0), ...s.stocks.expand((r) => r)];
        cards.addAll(s.piles.expand((r) => r));
        cards.addAll(s.side.expand((r) => r));
        expect(cards.toSet().length, 40);
        expect(cards.length, 40);
      }
      expect(s.over, isTrue, reason: 'seed $seed');
    }
  });

  test('rules.dart and model.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/model.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
