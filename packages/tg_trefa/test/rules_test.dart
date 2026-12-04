import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_trefa/tg_trefa.dart';

final rules = TrefaRules();

/// A running state: [target], [turn] to roll, A's roll [aDice]/[aFaces] already on the table (or none).
TrefaState at({
  int target = 10,
  int round = 0,
  Seat turn = Seat.a,
  List<int> aDice = const [],
  List<int> aFaces = const [],
  List<int> score = const [0, 0],
  int rng = 1,
  Map<String, Object?> config = const {},
}) => TrefaState(
  config: TrefaConfig.fromJson(config),
  target: target,
  round: round,
  turn: turn,
  dice: [aDice, const []],
  faces: [aFaces, const []],
  score: score,
  last: TrefaRound.none,
  over: false,
  winner: null,
  rng: rng,
);

/// The first rng state from 1 up whose roll of [dice] sums to [sum].
int rngRolling(List<int> dice, int sum) {
  for (var r = 1; ; r++) {
    final p = Prng(r);
    if (dice.fold(0, (s, d) => s + 1 + p.nextInt(d)) == sum) return r;
  }
}

void main() {
  test('init draws the target in range and is deterministic', () {
    for (var seed = 0; seed < 200; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.target, inInclusiveRange(2, 30));
      expect(rules.stateToJson(s), rules.stateToJson(rules.init(const {}, seed)));
      expect(s.turn, Seat.a);
      expect(s.score, [0, 0]);
    }
  });

  test('41 legal combos of 1–3 different dice, by size then lexicographic', () {
    final legal = rules.legalActions(rules.init(const {}, 1), Seat.a);
    expect(legal, hasLength(41));
    expect(legal.first.dice, [4]);
    expect(legal[6].dice, [4, 6]);
    expect(legal.last.dice, [10, 12, 20]);
    expect(rules.legalActions(rules.init(const {}, 1), Seat.b), isEmpty);
  });

  test('the different-dice rule: no repeats, ascending, 1..3 from the pool, own turn only', () {
    final s = rules.init(const {}, 3);
    for (final bad in [
      <int>[],
      [6, 6],
      [8, 4],
      [7],
      [4, 6, 8, 10],
    ]) {
      expect(() => rules.apply(s, TrefaAction(Seat.a, bad)), throwsA(isA<IllegalAction>()), reason: '$bad');
    }
    expect(() => rules.apply(s, TrefaAction(Seat.b, const [6])), throwsA(isA<IllegalAction>()));
    expect(rules.apply(s, TrefaAction(Seat.a, const [4, 6, 8])).faces[0], hasLength(3));
  });

  test('the first roll passes the turn, faces come from the rng in dice order', () {
    final s = at(rng: 77);
    final n = rules.apply(s, TrefaAction(Seat.a, const [6, 20]));
    final p = Prng(77);
    expect(n.faces[0], [1 + p.nextInt(6), 1 + p.nextInt(20)]);
    expect(n.rng, p.state);
    expect(n.turn, Seat.b);
    expect(n.round, 0);
  });

  test('scoring: exact 2, closer 1, equally far nobody', () {
    expect(TrefaRules.pointsOf(0, 0), 2);
    expect(TrefaRules.pointsOf(0, 3), 2);
    expect(TrefaRules.pointsOf(2, 3), 1);
    expect(TrefaRules.pointsOf(3, 2), 0);
    expect(TrefaRules.pointsOf(2, 2), 0);
    // A has 7 to a target of 10 (distance 3); B rolls a d20.
    for (final (sum, points) in [(13, (0, 0)), (11, (0, 1)), (10, (0, 2)), (1, (1, 0))]) {
      final s = at(turn: Seat.b, aDice: [8], aFaces: [7], rng: rngRolling([20], sum));
      final n = rules.apply(s, TrefaAction(Seat.b, const [20]));
      expect((n.last.points[0], n.last.points[1]), points, reason: 'B rolled $sum');
      expect(n.round, 1);
      expect(n.turn, Seat.b, reason: 'B starts the odd round');
      expect(n.dice, [<int>[], <int>[]]);
    }
  });

  test('tie at distance: events say missed tie', () {
    final s = at(turn: Seat.b, aDice: [8], aFaces: [7], rng: rngRolling([20], 13));
    final a = TrefaAction(Seat.b, const [20]);
    final n = rules.apply(s, a);
    final types = rules.events(s, a, n).map((e) => '${e.type.name}:${e.detail}').toList();
    expect(types, ['rolled:', 'missed:tie', 'turnPassed:']);
  });

  test('win at 5 and the end events', () {
    final s = at(target: 9, turn: Seat.b, aDice: [4, 6], aFaces: [3, 6], score: [4, 1], rng: rngRolling([4], 2));
    final a = TrefaAction(Seat.b, const [4]);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(n.score, [6, 1]);
    expect(rules.result(n)!.toJson(), {
      'winner': 'a',
      'score': {'a': 6, 'b': 1},
      'stars': 3,
      'rounds': 1,
    });
    final ev = rules.events(s, a, n);
    expect(ev.map((e) => e.type), [GameEventType.rolled, GameEventType.scored, GameEventType.won]);
    expect(ev[1].detail, 'exact');
    expect(rules.legalActions(n, Seat.a), isEmpty);
  });

  test('both reach the goal equally: play on', () {
    final s = at(target: 3, turn: Seat.b, aDice: [4], aFaces: [3], score: [4, 4], rng: rngRolling([4], 3));
    final n = rules.apply(s, TrefaAction(Seat.b, const [4]));
    expect(n.score, [6, 6]);
    expect(n.over, isFalse);
  });

  test('max rounds: equal score is a draw', () {
    final s = at(
      target: 10,
      turn: Seat.b,
      aDice: [8],
      aFaces: [7],
      rng: rngRolling([20], 13),
      config: {'maxRounds': 1},
    );
    final a = TrefaAction(Seat.b, const [20]);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(rules.result(n)!.winner, isNull);
    expect(rules.events(s, a, n).last.type, GameEventType.draw);
  });

  test('AI: the starter minimises the expected distance', () {
    expect(rules.aiAction(at(target: 2), Seat.a, 5, Prng(1)).dice, [4]);
    expect(rules.aiAction(at(target: 30), Seat.a, 5, Prng(1)).dice, [10, 12, 20]);
    expect(rules.aiAction(at(target: 7), Seat.a, 5, Prng(1)).dice, [4, 6]);
  });

  test('AI: an aware second roller plays against the first sum', () {
    // A hit 18 exactly: only an exact hit helps B, so B goes for the best chance of 18.
    final s = at(target: 18, turn: Seat.b, aDice: [8, 12], aFaces: [6, 12]);
    final b = rules.aiAction(s, Seat.b, 5, Prng(1));
    final (n, d) = TrefaRules.valueOf(s, Seat.b, b.dice, aware: true);
    for (final a in rules.legalActions(s, Seat.b)) {
      final (n2, d2) = TrefaRules.valueOf(s, Seat.b, a.dice, aware: true);
      expect(n2 * d <= n * d2, isTrue, reason: '${a.dice} beats ${b.dice}');
    }
  });

  test('AI level 1 is random but legal', () {
    final s = rules.init(const {}, 5);
    final ai = Prng(9);
    final seen = <String>{};
    for (var i = 0; i < 30; i++) {
      final a = rules.aiAction(s, Seat.a, 1, ai);
      expect(TrefaRules.validDice(s.config, a.dice), isTrue);
      seen.add(a.dice.join(','));
    }
    expect(seen.length, greaterThan(5));
  });

  test('distribution counts every outcome', () {
    final d = TrefaRules.distribution([4, 6]);
    expect(d.fold(0, (x, y) => x + y), 24);
    expect(d[2], 1);
    expect(d[10], 1);
    expect(d[5], 4);
  });

  test('explain: score when the combo can hit the target', () {
    final s = at(target: 25);
    expect(rules.explain(s, TrefaAction(Seat.a, const [4])), HintReason.generic);
    expect(rules.explain(s, TrefaAction(Seat.a, const [8, 20])), HintReason.score);
  });

  test('view has no rng and adds goal, pool and maxDice', () {
    final v = rules.view(rules.init(const {}, 1), null);
    expect(v.containsKey('rng'), isFalse);
    expect(v['goal'], 5);
    expect(v['pool'], [4, 6, 8, 10, 12, 20]);
    expect(v['maxDice'], 3);
  });

  test('a whole AI game ends', () {
    for (var seed = 1; seed < 40; seed++) {
      final ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
      var s = rules.init(const {}, seed);
      var steps = 0;
      while (!s.over) {
        s = rules.apply(s, rules.aiAction(s, s.turn, 1 + seed % 5, ai[s.turn]!));
        steps++;
      }
      expect(steps, lessThanOrEqualTo(40));
      expect(rules.result(s), isNotNull);
    }
  });

  test('rules.dart and config.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/config.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
