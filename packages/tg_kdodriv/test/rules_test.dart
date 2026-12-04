import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kdodriv/tg_kdodriv.dart';

final rules = KdodrivRules();

KdodrivState only(int kind, int seed, [Map<String, Object?> more = const {}]) => rules.init({
  'kinds': [kind],
  ...more,
}, seed);

/// Ticks until the challenge shows.
KdodrivState toGo(KdodrivState s) => rules.apply(s, KdodrivAction.tick(s.left));

/// Ticks until the next round is dealt (or the game ends).
KdodrivState toNext(KdodrivState s) => rules.apply(s, KdodrivAction.tick(s.left));

KdodrivAction wrong(KdodrivState s, Seat seat) => KdodrivAction.tap(seat, s.answer == 0 ? 1 : 0);

/// [winner] takes one round; the game moves on to the next one.
KdodrivState take(KdodrivState s, Seat winner) {
  final g = toGo(s);
  return toNext(rules.apply(g, KdodrivAction.tap(winner, g.answer)));
}

List<String> types(KdodrivState s, KdodrivAction a) => [
  for (final e in rules.events(s, a, rules.apply(s, a))) '${e.type.name}:${e.seat?.id ?? ''}:${e.detail}',
];

void main() {
  test('init deals round 1 in ready with a wait in range, deterministically', () {
    for (var seed = 1; seed < 60; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.round, 1);
      expect(s.ready, isTrue);
      expect(s.left, inInclusiveRange(s.config.waitMin, s.config.waitMax));
      expect(rules.init(const {}, seed).toJson(), s.toJson());
    }
    expect(rules.toMove(rules.init(const {}, 1)), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
  });

  test('all three kinds come up over seeds', () {
    expect({for (var seed = 1; seed < 60; seed++) rules.init(const {}, seed).kindId}, {'wake', 'find', 'count'});
  });

  test('find: the target is in the grid exactly once, the rest are other animals', () {
    for (var seed = 1; seed < 80; seed++) {
      final s = only(1, seed);
      expect(s.grid, hasLength(9));
      expect(s.grid.where((x) => x == s.target), hasLength(1));
      expect(s.grid.every((x) => x >= 0 && x < 8), isTrue);
      expect(s.picks, 9);
    }
  });

  test('count: consecutive options from 1 that hold the count', () {
    for (var seed = 1; seed < 80; seed++) {
      final s = only(2, seed);
      expect(s.count, inInclusiveRange(2, 9));
      expect(s.options, hasLength(4));
      expect(s.options.first, greaterThanOrEqualTo(1));
      expect(s.options, [for (var i = 0; i < 4; i++) s.options.first + i]);
      expect(s.options[s.answer], s.count);
    }
  });

  test('a tap before the challenge shows is a point for the other seat', () {
    final s = only(0, 3);
    final a = const KdodrivAction.tap(Seat.a, 0);
    final t = rules.apply(s, a);
    expect(t.scoreB, 1);
    expect(t.scoreA, 0);
    expect(t.done, isTrue);
    expect(t.left, t.config.showTicks);
    expect(t.outcome, 'early');
    expect(types(s, a), ['mismatched:a:early', 'scored:b:gift']);
    expect(rules.legalActions(t, Seat.b), isEmpty);
    expect(() => rules.apply(t, const KdodrivAction.tap(Seat.b, 0)), throwsA(isA<IllegalAction>()));
  });

  test('wake: once it wakes, the first tap wins', () {
    final g = toGo(only(0, 5));
    expect(g.go, isTrue);
    expect(g.left, g.config.goTicks);
    final a = const KdodrivAction.tap(Seat.b, 0);
    expect(types(g, a), ['scored:b:wake']);
    final t = rules.apply(g, a);
    expect(t.scoreB, 1);
    expect(t.outcome, 'win');
  });

  test('find and count: the right pick wins, a wrong one gives the point away', () {
    for (final kind in [1, 2]) {
      final g = toGo(only(kind, 7));
      expect(rules.apply(g, KdodrivAction.tap(Seat.a, g.answer)).scoreA, 1);
      final w = wrong(g, Seat.a);
      expect(types(g, w), ['mismatched:a:wrong', 'scored:b:gift']);
      expect(rules.apply(g, w).scoreB, 1);
      expect(rules.explain(g, KdodrivAction.tap(Seat.a, g.answer)), HintReason.score);
      expect(rules.explain(g, w), HintReason.risk);
    }
    expect(() => rules.apply(only(1, 7), const KdodrivAction.tap(Seat.a, 9)), throwsA(isA<IllegalAction>()));
  });

  test('a challenge nobody taps runs out without a point', () {
    final g = toGo(only(1, 9));
    final a = KdodrivAction.tick(g.left);
    final t = rules.apply(g, a);
    expect(t.done, isTrue);
    expect(t.outcome, 'none');
    expect(t.scoreA + t.scoreB, 0);
    expect(types(g, a), ['missed::']);
  });

  test('many ticks at once equal single ticks, events included', () {
    var one = rules.init(const {}, 11);
    final many = rules.apply(one, const KdodrivAction.tick(400));
    final events = <String>[];
    for (var i = 0; i < 400 && !one.over; i++) {
      events.addAll(types(one, const KdodrivAction.tick(1)));
      one = rules.apply(one, const KdodrivAction.tick(1));
    }
    expect(many.toJson(), one.toJson());
    expect(types(rules.init(const {}, 11), const KdodrivAction.tick(400)), events);
    expect(events.where((e) => e.startsWith('missed')), isNotEmpty);
  });

  test('seven rounds, then the end with the result and stars', () {
    var s = rules.init(const {}, 13);
    final seen = <String>[];
    for (var r = 0; r < 7; r++) {
      expect(s.round, r + 1);
      final g = toGo(s);
      final d = rules.apply(g, KdodrivAction.tap(r < 5 ? Seat.a : Seat.b, g.answer));
      final a = KdodrivAction.tick(d.left);
      seen.addAll(types(d, a));
      s = rules.apply(d, a);
    }
    expect(s.over, isTrue);
    expect(seen, ['won:a:']);
    expect(rules.result(s)!.toJson(), {
      'winner': 'a',
      'score': {'a': 5, 'b': 2},
      'stars': 2,
      'rounds': 7,
    });
    expect(() => rules.apply(s, const KdodrivAction.tick(1)), throwsA(isA<IllegalAction>()));
  });

  test('a tie after the rounds plays extra rounds; the first point decides', () {
    var s = rules.init({'rounds': 2}, 17);
    s = take(s, Seat.a);
    s = take(s, Seat.b);
    expect(s.over, isFalse);
    expect(s.round, 3);
    expect(s.extra, 1);
    s = take(s, Seat.b);
    expect(s.over, isTrue);
    expect(rules.result(s)!.winner, Seat.b);
  });

  test('a tie after all extra rounds is a draw', () {
    var s = rules.init({'rounds': 1, 'extraRounds': 2}, 19);
    final events = <String>[];
    while (!s.over) {
      final g = toGo(s);
      final a = KdodrivAction.tick(g.left + g.config.showTicks);
      events.addAll(types(g, a));
      s = rules.apply(g, a);
    }
    expect(s.round, 3);
    expect(s.extra, 2);
    expect(events.last, 'draw::');
    expect(rules.result(s)!.stars, 1);
  });

  test('timeout ends the game at once', () {
    final s = take(rules.init(const {}, 21), Seat.b);
    final t = rules.apply(s, const KdodrivAction.timeout());
    expect(rules.result(t)!.winner, Seat.b);
    expect(rules.result(t)!.stars, 0);
  });

  test('stars: lead in points', () {
    expect(KdodrivResult(6, 1, 7, const [4, 2]).stars, 3);
    expect(KdodrivResult(4, 2, 7, const [4, 2]).stars, 2);
    expect(KdodrivResult(4, 3, 7, const [4, 2]).stars, 1);
    expect(KdodrivResult(3, 3, 10, const [4, 2]).stars, 1);
    expect(KdodrivResult(2, 5, 7, const [4, 2]).stars, 0);
  });

  test('AI: too early in ready, error rate per level in go', () {
    final ai = Prng(5);
    expect(rules.aiAction(only(1, 3), Seat.b, 5, ai), const KdodrivAction.tap(Seat.b, 0));
    final wake = toGo(
      only(0, 3, {
        'aiErrorPct': [100, 100, 100, 100, 100],
      }),
    );
    expect(rules.aiAction(wake, Seat.b, 1, ai), const KdodrivAction.tap(Seat.b, 0));
    for (final kind in [1, 2]) {
      final g = toGo(
        only(kind, 3, {
          'aiErrorPct': [100, 0, 0, 0, 0],
        }),
      );
      for (var i = 0; i < 20; i++) {
        expect(rules.aiAction(g, Seat.b, 1, ai).pick, isNot(g.answer));
        expect(rules.aiAction(g, Seat.b, 5, ai), KdodrivAction.tap(Seat.b, g.answer));
      }
    }
    final done = rules.apply(toGo(only(0, 3)), const KdodrivAction.tap(Seat.a, 0));
    expect(() => rules.aiAction(done, Seat.b, 5, ai), throwsA(isA<IllegalAction>()));
  });

  test('view hides the rng, and the challenge while in ready', () {
    final s = only(1, 8);
    final v = rules.view(s, Seat.a);
    expect(v.containsKey('rng'), isFalse);
    expect(v['grid'], isEmpty);
    expect(v['target'], -1);
    final g = rules.view(toGo(s), null);
    expect(g['grid'], s.grid);
    expect(g['target'], s.target);
  });

  test('marbles: distinct slots, jitter in range, deterministic', () {
    final m = kdodrivMarbles(12345, 9, 4, 3);
    expect(m, hasLength(9));
    expect(m.map((x) => x.slot).toSet(), hasLength(9));
    expect(m.every((x) => x.slot < 12 && x.jx.abs() <= 20 && x.jy.abs() <= 20), isTrue);
    expect(kdodrivMarbles(12345, 9, 4, 3), m);
  });

  test('bad config is refused', () {
    expect(() => rules.init({'kinds': <int>[]}, 1), throwsArgumentError);
    expect(() => rules.init({'waitMin': 5, 'waitMax': 2}, 1), throwsArgumentError);
    expect(() => rules.init({'animals': 1}, 1), throwsArgumentError);
  });

  test('JSON round trip of actions', () {
    for (final a in [const KdodrivAction.tap(Seat.b, 3), const KdodrivAction.tick(4), const KdodrivAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart and state.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/state.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
