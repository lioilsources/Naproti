import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_sneci/tg_sneci.dart';

final rules = SneciRules();

/// A running state after the draft: snails on [pos], A owns [a], B owns [b], [turn] to roll.
SneciState at(
  List<int> pos, {
  List<int> a = const [0, 1],
  List<int> b = const [2, 3],
  Seat turn = Seat.a,
  int length = 8,
  int seed = 1,
}) {
  final s0 = rules.init({'length': length, 'head': 0}, seed);
  return SneciState(
    config: s0.config,
    pos: pos,
    owner: [for (var i = 0; i < sneciSnails; i++) a.contains(i) ? Seat.a : (b.contains(i) ? Seat.b : null)],
    turn: turn,
    plies: 4,
    last: 0,
    over: false,
    winner: null,
    rng: s0.rng,
  );
}

/// The face the next roll of [s] shows.
int nextFace(SneciState s) => 1 + Prng(s.rng).nextInt(sneciSnails);

/// A state like [at] whose next roll shows [face] (searching seeds).
SneciState rolling(
  int face,
  List<int> pos, {
  Seat turn = Seat.a,
  List<int> a = const [0, 1],
  List<int> b = const [2, 3],
}) {
  for (var seed = 1; ; seed++) {
    final s = at(pos, turn: turn, a: a, b: b, seed: seed);
    if (nextFace(s) == face) return s;
  }
}

List<GameEventType> types(SneciState s, SneciAction a, SneciState n) =>
    rules.events(s, a, n).map((e) => e.type).toList();

void main() {
  test('start: free snails 0..head fields ahead, A picks first', () {
    final seen = <int>{};
    for (var seed = 1; seed <= 40; seed++) {
      final s = rules.init({'length': 8, 'head': 2}, seed);
      expect(s.owner.every((o) => o == null), isTrue);
      expect(s.turn, Seat.a);
      expect(s.drafting, isTrue);
      expect(s.last, 0);
      seen.addAll(s.pos);
    }
    expect(seen, {0, 1, 2});
    expect(rules.init({'head': 0}, 3).pos, List.filled(6, 0));
    expect(() => rules.init({'length': 3}, 1), throwsArgumentError);
    expect(() => rules.init({'length': 8, 'head': 7}, 1), throwsArgumentError);
  });

  test('the draft goes A, B, B, A and then A rolls', () {
    var s = rules.init(const {}, 5);
    final order = <Seat>[];
    for (final snail in [4, 0, 2, 5]) {
      expect(rules.legalActions(s, s.turn.other), isEmpty);
      expect(rules.legalActions(s, s.turn).map((a) => a.snail).toList(), s.free);
      order.add(s.turn);
      final a = SneciAction.pick(s.turn, snail);
      final n = rules.apply(s, a);
      expect(types(s, a, n), [GameEventType.moved, GameEventType.turnPassed]);
      expect(rules.events(s, a, n).first.detail, 'pick');
      s = n;
    }
    expect(order, [Seat.a, Seat.b, Seat.b, Seat.a]);
    expect(s.snailsOf(Seat.a), [4, 5]);
    expect(s.snailsOf(Seat.b), [0, 2]);
    expect(s.drafting, isFalse);
    expect(s.turn, Seat.a);
    expect(s.plies, 4);
    expect(rules.legalActions(s, Seat.a), [const SneciAction.roll(Seat.a)]);
    expect(rules.stateToJson(s)['owner'], 'b.b.aa');
  });

  test('illegal: a taken snail, rolling in the draft, picking after it, the wrong seat', () {
    final s = rules.apply(rules.init(const {}, 1), const SneciAction.pick(Seat.a, 2));
    expect(() => rules.apply(s, const SneciAction.pick(Seat.b, 2)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const SneciAction.roll(Seat.b)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const SneciAction.pick(Seat.a, 3)), throwsA(isA<IllegalAction>()));
    final r = at(const [0, 0, 0, 0, 0, 0]);
    expect(() => rules.apply(r, const SneciAction.pick(Seat.a, 4)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(r, const SneciAction.roll(Seat.b)), throwsA(isA<IllegalAction>()));
  });

  test('the rolled colour moves its snail one field, every colour comes up', () {
    final seen = <int>{};
    for (var seed = 1; seed <= 100; seed++) {
      final s = at(const [0, 0, 0, 0, 0, 0], seed: seed);
      final n = rules.apply(s, const SneciAction.roll(Seat.a));
      seen.add(n.last);
      expect(n.pos.fold(0, (x, y) => x + y), 1);
      expect(n.pos[n.last - 1], 1);
      expect(n.turn, Seat.b);
    }
    expect(seen, {1, 2, 3, 4, 5, 6});
  });

  test('a free snail moves too, its owner is missing in moved', () {
    final s = rolling(6, const [2, 2, 2, 2, 2, 2]);
    const a = SneciAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.pos[5], 3);
    final ev = rules.events(s, a, n);
    expect(ev.map((e) => e.type), [GameEventType.rolled, GameEventType.moved, GameEventType.turnPassed]);
    expect(ev[0].pieces, [5]);
    expect(ev[1].seat, isNull);
    expect(ev[1].cells, [2, 3]);
  });

  test('nearWin when an owned snail reaches the last field before the finish', () {
    final s = rolling(3, const [0, 0, 6, 0, 0, 0], turn: Seat.a);
    const a = SneciAction.roll(Seat.a);
    final n = rules.apply(s, a);
    final ev = rules.events(s, a, n);
    expect(ev.map((e) => e.type), [
      GameEventType.rolled,
      GameEventType.moved,
      GameEventType.nearWin,
      GameEventType.turnPassed,
    ]);
    expect(ev[1].seat, Seat.b);
    expect(ev[2].seat, Seat.b);
  });

  test('an owned snail at the finish wins for its owner, whoever rolled', () {
    final s = rolling(4, const [3, 5, 1, 7, 0, 0]);
    const a = SneciAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(n.winner, Seat.b);
    expect(rules.toMove(n), isNull);
    expect(types(s, a, n).last, GameEventType.won);
    final r = rules.result(n)!;
    expect(r.toJson()['score'], {'a': 5, 'b': 8});
    expect(r.stars, 1);
    expect(() => rules.apply(n, const SneciAction.roll(Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('a free snail at the finish decides nothing and later rolls of it pass', () {
    final s = rolling(5, const [0, 0, 0, 0, 7, 0]);
    final n = rules.apply(s, const SneciAction.roll(Seat.a));
    expect(n.pos[4], 8);
    expect(n.over, isFalse);
    final s2 = rolling(5, const [0, 0, 0, 0, 8, 0], turn: Seat.b);
    const b = SneciAction.roll(Seat.b);
    final n2 = rules.apply(s2, b);
    expect(n2.pos, s2.pos);
    expect(n2.turn, Seat.a);
    expect(types(s2, b, n2), [GameEventType.rolled, GameEventType.turnPassed]);
  });

  test('timeout: the furthest snail decides, then the second, else a draw', () {
    final lead = rules.apply(at(const [5, 1, 4, 4, 0, 0]), const SneciAction.timeout());
    expect(lead.winner, Seat.a);
    final second = rules.apply(at(const [5, 1, 5, 2, 0, 0]), const SneciAction.timeout());
    expect(second.winner, Seat.b);
    final draw = rules.apply(at(const [3, 2, 2, 3, 0, 0]), const SneciAction.timeout());
    expect(draw.over, isTrue);
    expect(draw.winner, isNull);
    expect(rules.result(draw)!.stars, 2);
    expect(
      rules.events(at(const [3, 2, 2, 3, 0, 0]), const SneciAction.timeout(), draw).single.type,
      GameEventType.draw,
    );
  });

  test('AI: level 1 picks any free snail, higher levels one of the furthest; the roll is the only action', () {
    final s = rules.init({'length': 8, 'head': 2}, 9);
    final top = s.pos.reduce((x, y) => x > y ? x : y);
    final any = <int>{};
    final stream = Prng(7);
    for (var k = 1; k <= 60; k++) {
      final a1 = rules.aiAction(s, Seat.a, 1, stream);
      any.add(a1.snail!);
      final a5 = rules.aiAction(s, Seat.a, 5, Prng(k));
      expect(s.pos[a5.snail!], top);
      expect(rules.aiAction(s, Seat.a, 3, Prng(k)).op, SneciOp.pick);
    }
    expect(any, {0, 1, 2, 3, 4, 5});
    final r = at(const [0, 0, 0, 0, 0, 0], turn: Seat.b);
    expect(rules.aiAction(r, Seat.b, 2, Prng(1)), const SneciAction.roll(Seat.b));
    expect(() => rules.aiAction(r, Seat.a, 2, Prng(1)), throwsA(isA<IllegalAction>()));
  });

  test('json round trip of actions; view hides rng', () {
    for (final a in const [SneciAction.pick(Seat.b, 3), SneciAction.roll(Seat.a), SneciAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
    expect(() => rules.actionFromJson({'by': 'a', 'op': 'pick'}), throwsA(isA<IllegalAction>()));
    final v = rules.view(rules.init(const {}, 1), Seat.a);
    expect(v.containsKey('rng'), isFalse);
    expect(v['owner'], '......');
  });

  test('a whole game with AI on both seats ends', () {
    for (var seed = 1; seed <= 30; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      var n = 0;
      while (!s.over && n++ < 2000) {
        final seat = rules.toMove(s)!;
        s = rules.apply(s, rules.aiAction(s, seat, 1 + seed % 5, ai[seat]!));
      }
      expect(s.over, isTrue);
      expect(s.winner, isNotNull);
      expect(s.pos[s.snailsOf(s.winner!).firstWhere((i) => s.pos[i] == 8)], 8);
    }
  });

  test('rules.dart is pure Dart', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
