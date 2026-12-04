import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_postreh/tg_postreh.dart';

final rules = PostrehRules();

PostrehAction right(PostrehState s, Seat seat) => PostrehAction.tap(seat, rules.answer(s, seat));

PostrehAction wrong(PostrehState s, Seat seat) =>
    PostrehAction.tap(seat, rules.symbolsOf(s, s.cardOf(seat)).firstWhere((x) => x != rules.answer(s, seat)));

/// [seat] takes the middle card, then the won card's pause runs out.
PostrehState take(PostrehState s, Seat seat) {
  final t = rules.apply(s, right(s, seat));
  return t.over ? t : rules.apply(t, PostrehAction.tick(t.pause > 0 ? t.pause : 1));
}

void main() {
  for (final n in [2, 3, 5]) {
    test('order $n: n²+n+1 cards of n+1 symbols, any two share exactly one', () {
      final deck = postrehDeck(n);
      expect(deck, hasLength(n * n + n + 1));
      for (final card in deck) {
        expect(card, hasLength(n + 1));
        expect(card.toSet(), hasLength(n + 1));
        expect(card.every((x) => x >= 0 && x < deck.length), isTrue);
      }
      for (var i = 0; i < deck.length; i++) {
        for (var j = i + 1; j < deck.length; j++) {
          expect(deck[i].where(deck[j].contains), hasLength(1), reason: 'cards $i and $j');
        }
      }
      for (var sym = 0; sym < deck.length; sym++) {
        expect(deck.where((c) => c.contains(sym)), hasLength(n + 1), reason: 'symbol $sym');
      }
    });
  }

  test('orders other than 2, 3, 5, 7 are refused', () {
    expect(() => postrehDeck(4), throwsArgumentError);
    expect(() => rules.init({'order': 6}, 1), throwsArgumentError);
  });

  test('init deals three different cards and keeps the rest in the deck', () {
    final s = rules.init(const {}, 3);
    expect({s.middle, s.cardA, s.cardB}, hasLength(3));
    expect(s.deck, hasLength(28));
    expect({...s.deck, s.middle, s.cardA, s.cardB}, hasLength(31));
    expect(rules.toMove(s), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
    expect(rules.init(const {}, 3).toJson(), s.toJson());
  });

  test('a right tap takes the middle card; the next one waits for the pause', () {
    final s = rules.init(const {}, 5);
    final a = right(s, Seat.a);
    final t = rules.apply(s, a);
    expect(t.cardA, s.middle);
    expect(t.scoreA, 1);
    expect(t.middle, s.deck.first);
    expect(t.pause, t.config.showTicks);
    expect(rules.events(s, a, t).map((e) => e.toJson()), [
      {
        'type': 'matched',
        'seat': 'a',
        'pieces': [s.middle],
        'cells': [a.symbol],
      },
    ]);
    expect(rules.legalActions(t, Seat.b), isEmpty);
    expect(() => rules.apply(t, right(t, Seat.b)), throwsA(isA<IllegalAction>()));
    final u = rules.apply(t, PostrehAction.tick(t.pause));
    expect(u.pause, 0);
    expect(rules.legalActions(u, Seat.b), hasLength(6));
  });

  test('a wrong tap stops the seat for freezeTicks, the other plays on', () {
    final s = rules.init(const {}, 5);
    final w = wrong(s, Seat.a);
    final t = rules.apply(s, w);
    expect(rules.events(s, w, t).single.type, GameEventType.mismatched);
    expect(t.isFrozen(Seat.a), isTrue);
    expect(t.scoreA, 0);
    expect(() => rules.apply(t, right(t, Seat.a)), throwsA(isA<IllegalAction>()));
    expect(rules.legalActions(t, Seat.b), isNotEmpty);
    final u = rules.apply(t, PostrehAction.tick(t.config.freezeTicks - 1));
    expect(u.isFrozen(Seat.a), isTrue);
    final v = rules.apply(u, const PostrehAction.tick(1));
    expect(v.isFrozen(Seat.a), isFalse);
    expect(rules.apply(v, right(v, Seat.a)).scoreA, 1);
  });

  test('a tap on a symbol not on the own card is illegal', () {
    final s = rules.init(const {}, 5);
    final off = List.generate(31, (i) => i).firstWhere((x) => !rules.symbolsOf(s, s.cardA).contains(x));
    expect(() => rules.apply(s, PostrehAction.tap(Seat.a, off)), throwsA(isA<IllegalAction>()));
  });

  test('streak, nearWin, the end and the result', () {
    var s = rules.init({'order': 3}, 9);
    final seen = <GameEventType>[];
    while (!s.over) {
      final a = right(s, Seat.a);
      final t = rules.apply(s, a);
      seen.addAll(rules.events(s, a, t).map((e) => e.type));
      s = t.over ? t : rules.apply(t, PostrehAction.tick(t.pause));
    }
    expect(s.scoreA, 11);
    expect(s.middle, -1);
    expect(seen.where((e) => e == GameEventType.streak), hasLength(1));
    expect(seen.where((e) => e == GameEventType.nearWin), hasLength(1));
    expect(seen.last, GameEventType.won);
    final r = rules.result(s)!;
    expect(r.toJson(), {
      'winner': 'a',
      'score': {'a': 11, 'b': 0},
      'stars': 3,
      'total': 11,
    });
    expect(() => rules.apply(s, const PostrehAction.tick(1)), throwsA(isA<IllegalAction>()));
  });

  test('stars: lead share of all middle cards', () {
    expect(PostrehResult(20, 9, 29, const [40, 15]).stars, 2);
    expect(PostrehResult(15, 14, 29, const [40, 15]).stars, 1);
    expect(PostrehResult(22, 7, 29, const [40, 15]).stars, 3);
    expect(PostrehResult(3, 3, 29, const [40, 15]).stars, 1);
    expect(PostrehResult(3, 4, 29, const [40, 15]).stars, 0);
  });

  test('timeout ends the game; equal cards are a draw', () {
    var s = rules.init(const {}, 2);
    s = take(s, Seat.a);
    s = take(s, Seat.b);
    final t = rules.apply(s, const PostrehAction.timeout());
    expect(rules.result(t)!.winner, isNull);
    expect(rules.events(s, const PostrehAction.timeout(), t).single.type, GameEventType.draw);
  });

  test('AI: error rate per level, always a tap on the own card', () {
    final s = rules.init({
      'aiErrorPct': [100, 0, 0, 0, 0],
    }, 4);
    final ai = Prng(11);
    for (var i = 0; i < 20; i++) {
      expect(rules.aiAction(s, Seat.b, 1, ai), isNot(right(s, Seat.b)));
      expect(rules.aiAction(s, Seat.b, 5, ai), right(s, Seat.b));
    }
    final t = rules.apply(s, wrong(s, Seat.b));
    expect(() => rules.aiAction(t, Seat.b, 5, ai), throwsA(isA<IllegalAction>()));
  });

  test('view hides the deck order and the rng', () {
    final s = rules.init(const {}, 8);
    final v = rules.view(s, Seat.a);
    expect(v.containsKey('deck'), isFalse);
    expect(v.containsKey('rng'), isFalse);
    expect(v['left'], 28);
    expect(rules.explain(s, right(s, Seat.a)), HintReason.score);
    expect(rules.explain(s, wrong(s, Seat.a)), HintReason.risk);
  });

  test('card look is a deterministic permutation with sizes in range', () {
    final s = rules.init(const {}, 8);
    final syms = rules.symbolsOf(s, s.middle);
    final l = postrehLook(s.look, s.middle, syms, minPct: 80, maxPct: 108);
    expect(l.symbols.toSet(), syms.toSet());
    expect(l.scale.every((x) => x >= 80 && x <= 108), isTrue);
    expect(l.rot.every((x) => x >= 0 && x < 360), isTrue);
    final again = postrehLook(s.look, s.middle, syms, minPct: 80, maxPct: 108);
    expect(again.symbols, l.symbols);
    expect(again.rot, l.rot);
  });

  test('JSON round trip of actions', () {
    for (final a in [const PostrehAction.tap(Seat.b, 7), const PostrehAction.tick(3), const PostrehAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
