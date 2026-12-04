import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_krtek/tg_krtek.dart';

const cfg = {
  'level': 2,
  'holes': 4,
  'gameTicks': 60,
  'firstSpawn': 3,
  'spawnEvery': [6, 5, 4, 4, 3],
  'upTicks': [14, 12, 10, 9, 8],
  'goldPct': 20,
  'bombPct': [0, 10, 15, 20, 25],
  'points': 10,
  'goldPoints': 30,
  'bombPenalty': 20,
  'starScores': [100, 60, 30],
  'aiMissPct': [30, 20, 14, 9, 5],
};

final rules = KrtekTable();

/// A state with [a] and [b] as the halves (kinds; left 5) and the given scores.
KrtekV2State with_(List<String> a, List<String> b, {int scoreA = 0, int scoreB = 0}) {
  final s = rules.init(cfg, 1);
  List<MoleHole> h(List<String> k) => [for (final x in k) x.isEmpty ? MoleHole.empty : MoleHole(x, 5)];
  return KrtekV2State(
    config: s.config,
    tick: s.tick,
    holesA: h(a),
    holesB: h(b),
    nextSpawn: s.nextSpawn,
    scoreA: scoreA,
    scoreB: scoreB,
    hitsA: 0,
    hitsB: 0,
    missesA: 0,
    missesB: 0,
    over: false,
    rng: s.rng,
  );
}

void main() {
  test('simultaneous, nobody to move; the tuning makes a valid config', () {
    final s = rules.init(krtekConfig(defaultTuning.games.krtek, 3), 7);
    expect(rules.turnModel, TurnModel.simultaneous);
    expect(rules.toMove(s), isNull);
    expect(s.holesA, hasLength(defaultTuning.games.krtek.holes));
    expect(rules.legalActions(s, Seat.b), hasLength(defaultTuning.games.krtek.holes));
  });

  test('moles pop up in the same hole of both halves at the same tick', () {
    var s = rules.init(cfg, 9);
    for (var t = 0; t < 60 && !s.over; t++) {
      s = rules.apply(s, const KrtekV2Action.tick(1));
      expect(s.toJson()['holes'], isNotNull);
      expect([for (final h in s.holesA) h.toJson()], [for (final h in s.holesB) h.toJson()]);
    }
    expect(s.over, isTrue);
    expect(s.missesA, s.missesB);
  });

  test('a hole one seat has not whacked yet is closed to new moles for both', () {
    var s = rules.init(cfg, 9);
    s = rules.apply(s, const KrtekV2Action.tick(3));
    final first = s.targets(Seat.a).single;
    s = rules.apply(s, KrtekV2Action.hit(Seat.a, first));
    // Seat A's hole stays empty while B's mole is still out there.
    while (s.holesB[first].kind.isNotEmpty) {
      expect(s.holesA[first].kind, '');
      s = rules.apply(s, const KrtekV2Action.tick(1));
    }
    expect(s.missesB, greaterThanOrEqualTo(1));
  });

  test('whacks score per seat; bombs cost but never below zero; empty holes do nothing', () {
    final s = with_(['mole', 'gold', 'bomb', ''], ['', '', '', 'mole'], scoreA: 10);
    final a0 = rules.apply(s, const KrtekV2Action.hit(Seat.a, 0));
    expect([a0.scoreA, a0.hitsA, a0.scoreB, a0.holesA[0].kind], [20, 1, 0, '']);
    expect(rules.apply(s, const KrtekV2Action.hit(Seat.a, 1)).scoreA, 40);
    final bomb = rules.apply(s, const KrtekV2Action.hit(Seat.a, 2));
    expect([bomb.scoreA, bomb.hitsA], [0, 0]);
    expect(rules.apply(s, const KrtekV2Action.hit(Seat.b, 0)).toJson(), s.toJson());
    expect(() => rules.apply(s, const KrtekV2Action.hit(Seat.b, 4)), throwsA(isA<IllegalAction>()));
  });

  test('events: scored, mismatched, comeback; missed on ticks; won at the end', () {
    final s = with_(['gold', 'bomb', '', ''], ['', '', '', ''], scoreB: 20);
    final gold = const KrtekV2Action.hit(Seat.a, 0);
    expect(
      [for (final e in rules.events(s, gold, rules.apply(s, gold))) e.toJson()],
      [
        {
          'type': 'scored',
          'seat': 'a',
          'cells': [0],
          'detail': 'gold',
        },
        {'type': 'comeback', 'seat': 'a'},
      ],
    );
    final bomb = const KrtekV2Action.hit(Seat.a, 1);
    expect(
      [for (final e in rules.events(s, bomb, rules.apply(s, bomb))) e.toJson()],
      [
        {
          'type': 'mismatched',
          'seat': 'a',
          'cells': [1],
          'detail': 'bomb',
        },
      ],
    );
    final tick = const KrtekV2Action.tick(5);
    final after = rules.apply(s, tick);
    expect(
      [for (final e in rules.events(s, tick, after)) e.toJson()],
      [
        {'type': 'missed', 'seat': 'a', 'detail': '1'},
      ],
    );
    final end = rules.apply(after, const KrtekV2Action.timeout());
    expect(rules.events(after, const KrtekV2Action.timeout(), end).single.toJson(), {'type': 'won', 'seat': 'b'});
    expect(rules.result(end)!.toJson()['winner'], 'b');
    expect(() => rules.apply(end, const KrtekV2Action.tick(1)), throwsA(isA<IllegalAction>()));
  });

  test('AI whacks the mole that hides first, misses at its rate, needs a mole', () {
    final s = with_(['', 'bomb', '', ''], ['', '', '', ''], scoreA: 0);
    expect(() => rules.aiAction(s, Seat.a, 5, Prng(1)), throwsA(isA<IllegalAction>()));
    final r = rules.init(cfg, 1);
    final two = KrtekV2State(
      config: r.config,
      tick: 0,
      holesA: r.holesA,
      holesB: const [MoleHole('mole', 9), MoleHole.empty, MoleHole('gold', 4), MoleHole('mole', 4)],
      nextSpawn: r.nextSpawn,
      scoreA: 0,
      scoreB: 0,
      hitsA: 0,
      hitsB: 0,
      missesA: 0,
      missesB: 0,
      over: false,
      rng: r.rng,
    );
    final ai = Prng(3);
    var aimed = 0;
    for (var i = 0; i < 200; i++) {
      if (rules.aiAction(two, Seat.b, 5, ai) == const KrtekV2Action.hit(Seat.b, 2)) aimed++;
    }
    // Level 5 misses 5 %, and a random whack may still land on hole 2.
    expect(aimed, greaterThan(180));
    expect(aimed, lessThan(200));
  });

  test('view hides only the rng; stars come from seat A score', () {
    final s = rules.init(cfg, 4);
    expect(rules.view(s, Seat.a).containsKey('rng'), isFalse);
    expect(rules.view(s, null)['holes'], s.toJson()['holes']);
    final r = KrtekV2Result(70, 90, const [100, 60, 30], (a: 0, b: 0), (a: 0, b: 0));
    expect([r.stars, r.winner], [2, Seat.b]);
  });
}
