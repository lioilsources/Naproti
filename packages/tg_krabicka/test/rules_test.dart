import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_krabicka/tg_krabicka.dart';

final rules = KrabickaRules();

/// A running state: boxes [a] and [b], [turn] to move, [need] to shut (0 = roll), [round] of the config.
KrabickaState at(
  List<int> a,
  List<int> b, {
  Seat turn = Seat.a,
  int need = 0,
  int round = 1,
  List<int> score = const [0, 0],
  Map<String, Object?> config = const {},
  int seed = 1,
}) {
  final s0 = rules.init(config, seed);
  return s0.copyWith(open: [a, b], turn: turn, need: need, round: round, score: score, banked: score, plies: 4);
}

/// Faces the next roll of [n] dice of [s] shows.
List<int> nextFaces(KrabickaState s, int n) {
  final r = Prng(s.rng);
  return [for (var i = 0; i < n; i++) 1 + r.nextInt(s.config.dice[i])];
}

/// [s] with an rng whose next roll of [n] dice sums to [total].
KrabickaState rolling(KrabickaState s, int total, {int? n}) {
  final k = n ?? s.config.dice.length;
  for (var seed = 1; ; seed++) {
    final t = s.copyWith(rng: Prng(seed).state);
    if (nextFaces(t, k).fold(0, (x, y) => x + y) == total) return t;
  }
}

List<GameEventType> types(KrabickaState s, KrabickaAction a, KrabickaState n) =>
    rules.events(s, a, n).map((e) => e.type).toList();

void main() {
  test('start: both boxes full, A rolls first', () {
    final s = rules.init(const {}, 5);
    expect(s.open, [
      [1, 2, 3, 4, 5, 6, 7, 8, 9],
      [1, 2, 3, 4, 5, 6, 7, 8, 9],
    ]);
    expect((s.turn, s.round, s.need, s.dice), (Seat.a, 1, 0, const <int>[]));
    expect(rules.legalActions(s, Seat.a), [const KrabickaAction.roll(Seat.a, 2)]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(
      rules
          .init({
            'tiles': 12,
            'dice': [12],
          }, 1)
          .open[0]
          .length,
      12,
    );
    expect(
      () => rules.init({
        'dice': [12, 6],
      }, 1),
      throwsArgumentError,
    );
    expect(() => rules.init({'tiles': 13}, 1), throwsArgumentError);
  });

  test('a roll stays within the dice and sets the sum to shut', () {
    for (var seed = 1; seed <= 100; seed++) {
      final s = rules.apply(rules.init(const {}, seed), const KrabickaAction.roll(Seat.a, 2));
      expect(s.dice.length, 2);
      expect(s.dice.every((f) => f >= 1 && f <= 6), isTrue);
      expect(s.need, s.dice[0] + s.dice[1]);
      expect(s.turn, Seat.a);
    }
  });

  test('combinations: fewer tiles first, then the higher tiles', () {
    final s = at([1, 2, 3, 4, 5, 6, 7, 8, 9], [], need: 9);
    final shuts = rules.legalActions(s, Seat.a).map((a) => a.tiles).toList();
    expect(shuts.take(5).toList(), [
      [9],
      [1, 8],
      [2, 7],
      [3, 6],
      [4, 5],
    ]);
    expect(shuts[5], [1, 2, 6]);
    expect(shuts.last, [2, 3, 4]);
    expect(shuts.length, 8);
  });

  test('shutting flips tiles down; shutting the box scores 0 and passes the turn', () {
    final s = at([2, 5, 7], [1, 2, 3, 4, 5, 6, 7, 8, 9], need: 7);
    final a = KrabickaAction.shut(Seat.a, const [2, 5]);
    final n = rules.apply(s, a);
    expect(n.open[0], [7]);
    expect((n.need, n.turn), (0, Seat.a));
    expect(types(s, a, n), [GameEventType.moved, GameEventType.nearWin]);
    expect(rules.events(s, a, n).first.pieces, [2, 5]);

    final last = at([7], [4], need: 7, turn: Seat.a, score: const [3, 5]);
    final b = KrabickaAction.shut(Seat.a, const [7]);
    final m = rules.apply(last, b);
    expect(m.open, [
      <int>[],
      [1, 2, 3, 4, 5, 6, 7, 8, 9],
    ]);
    expect(m.turn, Seat.b);
    expect(m.score, [3, 5]);
    expect(m.shut, [1, 0]);
    expect(types(last, b, m), [GameEventType.moved, GameEventType.scored, GameEventType.turnPassed]);
    expect(rules.events(last, b, m)[1].detail, 'shut');
    expect(() => rules.apply(s, KrabickaAction.shut(Seat.a, const [7, 2])), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, KrabickaAction.shut(Seat.a, const [3, 4])), throwsA(isA<IllegalAction>()));
  });

  test('no combination ends the turn: standing tiles are scored', () {
    final s = rolling(at([9], [1, 2, 3], turn: Seat.b), 2);
    final blocked = rolling(at([9], [5, 6], turn: Seat.b, score: const [4, 1]), 4);
    const a = KrabickaAction.roll(Seat.b, 2);
    final n = rules.apply(blocked, a);
    expect(n.score, [4, 12]);
    expect(n.banked, [4, 12]);
    expect((n.turn, n.round, n.need), (Seat.a, 2, 0));
    expect(n.open[0], [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(n.open[1], [5, 6]);
    final ev = rules.events(blocked, a, n);
    expect(ev.map((e) => e.type), [GameEventType.rolled, GameEventType.blocked, GameEventType.turnPassed]);
    expect(ev[1].pieces, [5, 6]);
    expect(rules.apply(s, a).need, 2);
  });

  test('one die only once 7, 8 and 9 are down', () {
    final high = at([1, 7], []);
    expect(rules.legalActions(high, Seat.a).map((a) => a.n), [2]);
    final low = at([1, 4, 6], []);
    expect(rules.legalActions(low, Seat.a).map((a) => a.n), [2, 1]);
    expect(KrabickaRules.oneDieAllowed(low), isTrue);
    final n = rules.apply(low, const KrabickaAction.roll(Seat.a, 1));
    expect(n.dice.length, 1);
    expect(rules.view(low, null)['oneDie'], isTrue);
    final off = at([1, 4, 6], [], config: const {'oneDie': false});
    expect(rules.legalActions(off, Seat.a).length, 1);
    final junior = at(
      [1, 2],
      [],
      config: const {
        'tiles': 6,
        'dice': [6],
      },
    );
    expect(rules.legalActions(junior, Seat.a), [const KrabickaAction.roll(Seat.a, 1)]);
  });

  test('the last round ends the game: lower total wins; timeout counts full rounds only', () {
    final s = rolling(at([1], [8, 9], turn: Seat.b, round: 3, score: const [20, 10]), 2);
    const a = KrabickaAction.roll(Seat.b, 2);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(n.score, [20, 27]);
    expect(n.winner, Seat.a);
    expect(n.open[0], [1]); // boxes stay as they ended
    expect(types(s, a, n).last, GameEventType.won);
    final r = rules.result(n)!;
    expect(r.toJson(), {
      'winner': 'a',
      'score': {'a': 20, 'b': 27},
      'stars': 3,
      'rounds': 3,
      'shut': [0, 0],
    });
    expect(rules.toMove(n), isNull);

    final mid = at([1, 2], [], round: 2, score: const [9, 9]).copyWith(score: [30, 9]);
    final t = rules.apply(mid, const KrabickaAction.timeout());
    expect(rules.result(t)!.toJson()['winner'], 'draw');
    expect(rules.result(t)!.stars, 2);
    expect(types(mid, const KrabickaAction.timeout(), t), [GameEventType.draw]);
  });

  test('DP: an empty box is worth 0, a full classic box about 11', () {
    final dp = KrabickaDp.of(9, const [6, 6], true);
    expect(dp.value(0), 0);
    expect(dp.value(511) ~/ KrabickaDp.scale, inInclusiveRange(9, 13));
    expect(dp.value(1 << 8), greaterThan(dp.value(1))); // a lone 9 is worse than a lone 1
  });

  test('AI: level 5 takes the best shut, every level stays legal and every game ends', () {
    final s = at([1, 2, 3, 4, 5, 6, 7, 8, 9], [], need: 9);
    final best = rules.aiAction(s, Seat.a, 5, Prng(1));
    expect(best, const KrabickaAction.shut(Seat.a, [9]));
    for (final config in [
      const <String, Object?>{},
      const {
        'tiles': 12,
        'dice': [12],
      },
      const {
        'tiles': 6,
        'dice': [6],
      },
    ]) {
      for (var seed = 1; seed <= 15; seed++) {
        var g = rules.init(config, seed);
        final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
        var guard = 0;
        while (!g.over) {
          final level = 1 + (guard % 5);
          final a = rules.aiAction(g, g.turn, level, ai[g.turn]!);
          expect(rules.legalActions(g, g.turn), contains(a));
          g = rules.apply(g, a);
          expect(++guard, lessThan(200));
        }
        expect(rules.result(g), isNotNull);
      }
    }
  });

  test('view hides the rng; actions round-trip', () {
    final s = rules.init(const {}, 3);
    final v = rules.view(s, null);
    expect(v.containsKey('rng'), isFalse);
    expect(v['tiles'], 9);
    for (final a in [
      const KrabickaAction.roll(Seat.b, 1),
      const KrabickaAction.shut(Seat.a, [2, 7]),
      const KrabickaAction.timeout(),
    ]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('explain: shutting the whole box is score', () {
    final s = at([3, 4], [], need: 7);
    expect(rules.explain(s, const KrabickaAction.shut(Seat.a, [3, 4])), HintReason.score);
    final t = at([3, 4, 7], [], need: 7);
    expect(rules.explain(t, const KrabickaAction.shut(Seat.a, [7])), HintReason.generic);
  });

  test('rules.dart and ai.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/ai.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
