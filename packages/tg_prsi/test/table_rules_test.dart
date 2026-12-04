import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_prsi/tg_prsi.dart';

const cfg = {
  'hand': 4,
  'roundsToWin': 3,
  'aiErrorPct': [40, 25, 12, 5, 0],
};

/// Every integer anywhere in a JSON value.
Iterable<int> ints(Object? v) sync* {
  if (v is int) yield v;
  if (v is List) {
    for (final x in v) {
      yield* ints(x);
    }
  }
}

/// [s] with the hand of [seat] swapped for the same number of cards from the draw pile.
PrsiV2State swapHidden(PrsiV2State s, Seat seat) {
  final hand = s.hand(seat);
  final n = hand.length < s.deck.length ? hand.length : s.deck.length;
  final newHand = [...s.deck.take(n), ...hand.skip(n)];
  final newDeck = [...hand.take(n), ...s.deck.skip(n)].reversed.toList();
  final inner = seat == Seat.a
      ? s.inner.copyWith(player: newHand, deck: newDeck, rng: s.inner.rng ^ 0x1234)
      : s.inner.copyWith(ai: newHand, deck: newDeck, rng: s.inner.rng ^ 0x1234);
  return PrsiV2State(inner);
}

void main() {
  test('a deal: seat A starts, only the mover acts, play and draw pass the turn with events', () {
    final t = PrsiTable();
    final s0 = t.init(cfg, 1);
    expect(t.toMove(s0), Seat.a);
    expect(s0.hand(Seat.a), hasLength(4));
    expect(s0.hand(Seat.b), hasLength(4));
    expect(t.legalActions(s0, Seat.b), isEmpty);
    final legal = t.legalActions(s0, Seat.a);
    expect(legal.last, const PrsiV2Action.draw(Seat.a));
    final play = legal.firstWhere((a) => a.isPlay);
    final s1 = t.apply(s0, play);
    expect(s1.pile.last, play.card);
    expect(s1.turn, Seat.b);
    final e1 = t.events(s0, play, s1);
    expect(e1.first.type, GameEventType.moved);
    expect(e1.first.pieces, [play.card]);
    expect(e1.last.type, GameEventType.turnPassed);
    expect(e1.last.seat, Seat.b);
    const draw = PrsiV2Action.draw(Seat.b);
    final s2 = t.apply(s1, draw);
    final e2 = t.events(s1, draw, s2);
    expect(e2.first.type, GameEventType.missed);
    expect(e2.first.pieces, [s2.hand(Seat.b).length - s1.hand(Seat.b).length]);
    expect(e2.last.type, GameEventType.turnPassed);
    expect(() => t.apply(s2, draw), throwsA(isA<IllegalAction>()));
  });

  test('a svršek takes a suit, a seven makes the other seat draw two', () {
    final t = PrsiTable();
    final s0 = t.init(cfg, 1);
    // Svršek of hearts (5) on top of anything, choosing acorns (3).
    final q = PrsiV2State(
      s0.inner.copyWith(player: [5, 9, 17], ai: [1, 2, 3], pile: [14], suit: 1, sevens: 0, ace: false),
    );
    expect(t.legalActions(q, Seat.a), contains(const PrsiV2Action.play(Seat.a, 5, 3)));
    final s1 = t.apply(q, const PrsiV2Action.play(Seat.a, 5, 3));
    expect(s1.suit, 3);
    expect(t.events(q, const PrsiV2Action.play(Seat.a, 5, 3), s1).first.detail, 'queen');
    // Seven of leaves (8) on a leaf: B must answer with a seven or draw 2.
    final sv = PrsiV2State(
      s0.inner.copyWith(player: [8, 9, 17], ai: [1, 2, 26], pile: [14], suit: 1, sevens: 0, ace: false),
    );
    final s2 = t.apply(sv, const PrsiV2Action.play(Seat.a, 8));
    expect(s2.sevens, 1);
    expect(t.legalActions(s2, Seat.b), [const PrsiV2Action.draw(Seat.b)]);
    final s3 = t.apply(s2, const PrsiV2Action.draw(Seat.b));
    expect(s3.hand(Seat.b), hasLength(5));
    expect(t.events(s2, const PrsiV2Action.draw(Seat.b), s3).first.detail, 'sevens');
    expect(t.explain(sv, const PrsiV2Action.play(Seat.a, 8)), HintReason.threat);
  });

  test('the last card wins the round: scored, then a new deal', () {
    final t = PrsiTable();
    final s0 = t.init(cfg, 3);
    final last = PrsiV2State(
      s0.inner.copyWith(player: [9], ai: [1, 2, 3], pile: [14], suit: 1, sevens: 0, ace: false, turn: 'player'),
    );
    const a = PrsiV2Action.play(Seat.a, 9);
    expect(t.explain(last, a), HintReason.score);
    final s1 = t.apply(last, a);
    expect(s1.wins(Seat.a), 1);
    expect(s1.round, 2);
    expect(s1.turn, Seat.b);
    final e = t.events(last, a, s1);
    expect(e.map((x) => x.type), [GameEventType.moved, GameEventType.scored, GameEventType.turnPassed]);
    expect(e[1].seat, Seat.a);
  });

  test('view hides the other hand, the draw pile order and the rng', () {
    final t = PrsiTable();
    for (var seed = 1; seed <= 30; seed++) {
      var s = t.init(cfg, seed);
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      for (var ply = 0; ply < 40 && !s.over; ply++) {
        for (final seat in Seat.values) {
          final v = t.view(s, seat);
          expect(v['hand'], s.hand(seat));
          expect(v.containsKey('rng'), isFalse);
          expect(v['deck'], s.deck.length);
          // Nothing in the view depends on the other hand or the draw pile: swap them and the view stays.
          expect(t.view(swapHidden(s, seat.other), seat), v, reason: 'seed $seed ply $ply ${seat.id}');
          expect(v.keys.toSet(), {
            'hand', 'count', 'deck', 'pile', 'suit', 'sevens', 'ace', 'turn', 'round', 'wins', 'last', 'over', //
          });
          // No card id of the other hand in the own hand part (ids elsewhere are public: the discard pile).
          expect(ints(v['hand']).toSet().intersection(s.hand(seat.other).toSet()), isEmpty);
        }
        final pub = t.view(s, null);
        expect(pub.containsKey('hand'), isFalse);
        expect(t.view(swapHidden(swapHidden(s, Seat.a), Seat.b), null), pub);
        final seat = t.toMove(s)!;
        s = t.apply(s, t.aiAction(s, seat, 3, ai[seat]!));
      }
    }
  });

  test('the AI plays either seat at every level and finishes the game', () {
    for (var level = 1; level <= 5; level++) {
      final t = PrsiTable();
      var s = t.init(cfg, level * 17);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = t.toMove(s)!;
        final a = t.aiAction(s, seat, level, ai[seat]!);
        expect(a.by, seat);
        expect(t.legalActions(s, seat), contains(a));
        s = t.apply(s, a);
        expect(++guard, lessThan(2000));
      }
      final r = t.result(s)!;
      expect(r.scoreA == 3 || r.scoreB == 3, isTrue);
      expect(r.toJson()['score'], {'a': r.scoreA, 'b': r.scoreB});
    }
  });

  test('actions round-trip through JSON', () {
    final t = PrsiTable();
    for (final a in const [
      PrsiV2Action.play(Seat.a, 5, 2),
      PrsiV2Action.play(Seat.b, 9),
      PrsiV2Action.draw(Seat.a),
      PrsiV2Action.stand(Seat.b),
      PrsiV2Action.timeout(),
    ]) {
      expect(t.actionFromJson(t.actionToJson(a)), a);
    }
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
