import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_rybky/tg_rybky.dart';

final rules = RybkyRules();

/// An empty pond (no start pairs) with [fish] put in by hand.
RybkyState pond(List<Fish> fish, {Map<String, Object?> config = const {}}) =>
    rules.init({'startPairs': 0, ...config}, 5).copy(fish: fish, nextId: 100);

Fish fish(int id, int size, int x, int y, {int vx = 0, int vy = 0}) =>
    Fish(id: id, size: size, x: x, y: y, vx: vx, vy: vy);

void main() {
  test('init: start pairs are twins turned about the pond centre, deterministic', () {
    final s = rules.init(const {}, 7);
    final c = s.config;
    expect(s.fish, hasLength(2 * c.startPairs));
    for (var i = 0; i < s.fish.length; i += 2) {
      final f = s.fish[i], t = s.fish[i + 1];
      expect([t.size, t.x, t.y, t.vx, t.vy], [f.size, c.width - f.x, c.height - f.y, -f.vx, -f.vy]);
      expect(f.y, inInclusiveRange(c.bank, c.height - c.bank));
    }
    expect(rules.init(const {}, 7).toJson(), s.toJson());
    expect(rules.toMove(s), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
  });

  test('a cast near a fish in the own half catches it; the line is back after reelTicks', () {
    final s = pond([fish(1, 2, 300, 1000), fish(2, 0, 700, 300)]);
    final a = const RybkyAction.cast(Seat.a, 330, 1050);
    final t = rules.apply(s, a);
    expect(t.fish.map((f) => f.id), [2]);
    expect(t.scoreA, 3);
    expect(t.caughtA, 1);
    expect(t.readyA, s.config.reelTicks);
    expect(rules.events(s, a, t).map((e) => e.toJson()), [
      {
        'type': 'scored',
        'seat': 'a',
        'pieces': [1],
        'detail': 'l',
      },
    ]);
    expect(() => rules.apply(t, a), throwsA(isA<IllegalAction>()));
    final u = rules.apply(t, RybkyAction.tick(t.config.reelTicks));
    expect(rules.isLegal(u, Seat.a, a), isTrue);
  });

  test('a cast into empty water misses and keeps the line out for missTicks', () {
    final s = pond([fish(1, 0, 300, 1000)]);
    final a = const RybkyAction.cast(Seat.a, 800, 1200);
    final t = rules.apply(s, a);
    expect(t.fish, hasLength(1));
    expect(t.readyA, s.config.missTicks);
    expect(rules.events(s, a, t).single.type, GameEventType.missed);
    expect(rules.canCast(t, Seat.b), isTrue);
  });

  test('each seat casts only into its own half; a fish there belongs to that seat', () {
    final s = pond([fish(1, 1, 500, 650), fish(2, 1, 500, 700)]);
    expect(rules.targets(s, Seat.a).map((f) => f.id), [2]);
    expect(rules.targets(s, Seat.b).map((f) => f.id), [1]);
    expect(() => rules.apply(s, const RybkyAction.cast(Seat.a, 500, 650)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const RybkyAction.cast(Seat.b, 500, 700)), throwsA(isA<IllegalAction>()));
    // B's cast right by the middle line takes only its own fish, A's the other one.
    final t = rules.apply(s, const RybkyAction.cast(Seat.b, 500, 699));
    expect(t.fish.map((f) => f.id), [2]);
    expect(rules.apply(t, const RybkyAction.cast(Seat.a, 500, 700)).fish, isEmpty);
  });

  test('the nearest fish bites; a caught fish is gone for every later cast', () {
    final s = pond([fish(1, 0, 400, 1000), fish(2, 1, 420, 1010)]);
    final t = rules.apply(s, const RybkyAction.cast(Seat.a, 418, 1010));
    expect(t.fish.map((f) => f.id), [1], reason: 'the nearest fish');
    final u = rules.apply(t, RybkyAction.tick(t.config.reelTicks));
    final v = rules.apply(u, const RybkyAction.cast(Seat.a, 418, 1010));
    expect(v.fish, isEmpty, reason: 'fish 1 is within its radius plus reach');
    final w = rules.apply(rules.apply(v, const RybkyAction.tick(10)), const RybkyAction.cast(Seat.a, 418, 1010));
    expect(w.scoreA, v.scoreA);
  });

  test('fish swim, bounce off the banks and leave beyond the side edges', () {
    final c = rules.init(const {}, 1).config;
    final s = pond([fish(1, 0, 500, c.bank + 2, vx: 8, vy: -4), fish(2, 0, c.width + c.out - 3, 600, vx: 8)]);
    final t = rules.apply(s, const RybkyAction.tick(1));
    expect(t.fish.map((f) => f.toJson()), [
      {'id': 1, 'size': 0, 'x': 508, 'y': c.bank + 2, 'vx': 8, 'vy': 4},
    ]);
  });

  test('a new pair every spawnEvery ticks while there is room, then the rng rests', () {
    var s = rules.init({'startPairs': 0, 'spawnEvery': 3, 'maxFish': 4}, 9);
    s = rules.apply(s, const RybkyAction.tick(3));
    expect(s.fish, hasLength(2));
    final c = s.config, f = s.fish[0], t = s.fish[1];
    expect(f.x == -c.out || f.x == c.width + c.out, isTrue);
    expect([t.x, t.y, t.vx], [c.width - f.x, c.height - f.y, -f.vx]);
    s = rules.apply(s, const RybkyAction.tick(3));
    expect(s.fish, hasLength(4));
    final rng = s.rng;
    s = rules.apply(s, const RybkyAction.tick(3));
    expect(s.fish, hasLength(4));
    expect(s.rng, rng);
    expect(s.nextSpawn, 3);
  });

  test('the clock ends the game; more points wins; stars by the lead', () {
    var s = pond([fish(1, 2, 500, 1000)], config: {'gameTicks': 20});
    s = rules.apply(s, const RybkyAction.cast(Seat.a, 500, 1000));
    final a = const RybkyAction.tick(50);
    final t = rules.apply(s, a);
    expect(t.over, isTrue);
    expect(t.tick, 20);
    expect(rules.events(s, a, t).single.toJson(), {'type': 'won', 'seat': 'a'});
    expect(rules.result(t)!.toJson(), {
      'winner': 'a',
      'score': {'a': 3, 'b': 0},
      'stars': 2,
      'caught': {'a': 1, 'b': 0},
    });
    expect(() => rules.apply(t, const RybkyAction.tick(1)), throwsA(isA<IllegalAction>()));
    expect(RybkyResult(10, 2, 0, 0, const [8, 3]).stars, 3);
    expect(RybkyResult(4, 4, 0, 0, const [8, 3]).stars, 1);
    expect(RybkyResult(3, 4, 0, 0, const [8, 3]).stars, 0);
    expect(RybkyResult(5, 4, 0, 0, const [8, 3]).stars, 1);
  });

  test('comeback when a catch turns a loss into the lead; timeout at a tie is a draw', () {
    var s = pond([fish(1, 0, 500, 300), fish(2, 2, 500, 1100)]);
    s = rules.apply(s, const RybkyAction.cast(Seat.b, 500, 300));
    final a = const RybkyAction.cast(Seat.a, 500, 1100);
    final t = rules.apply(s, a);
    expect(rules.events(s, a, t).map((e) => e.type), [GameEventType.scored, GameEventType.comeback]);
    final e = pond(const []);
    final u = rules.apply(e, const RybkyAction.timeout());
    expect(rules.result(u)!.winner, isNull);
    expect(rules.events(e, const RybkyAction.timeout(), u).single.type, GameEventType.draw);
  });

  test('AI: level 5 goes for the biggest fish, misses cast into the own half, no target is illegal', () {
    final s = pond(
      [fish(1, 0, 200, 900), fish(2, 2, 600, 1200), fish(3, 1, 800, 1000), fish(4, 2, 500, 200)],
      config: {
        'aiMissPct': [0, 0, 0, 0, 0],
      },
    );
    final ai = Prng(3);
    for (var i = 0; i < 20; i++) {
      expect(rules.aiAction(s, Seat.a, 5, ai), const RybkyAction.cast(Seat.a, 600, 1200));
    }
    final m = pond(
      s.fish,
      config: {
        'aiMissPct': [100, 100, 100, 100, 100],
      },
    );
    for (var i = 0; i < 20; i++) {
      final a = rules.aiAction(m, Seat.b, 1, ai);
      expect(RybkyRules.inHalf(m.config, Seat.b, a.x, a.y), isTrue);
    }
    final b = pond([fish(1, 0, 200, 900)]);
    expect(() => rules.aiAction(b, Seat.b, 3, ai), throwsA(isA<IllegalAction>()));
  });

  test('legal sample, view without rng, explain, JSON round trip', () {
    final s = pond([fish(1, 0, 200, 900), fish(2, 1, 300, 200)]);
    expect(rules.legalActions(s, Seat.a), [const RybkyAction.cast(Seat.a, 200, 900)]);
    expect(rules.view(s, Seat.a).containsKey('rng'), isFalse);
    expect(rules.explain(s, const RybkyAction.cast(Seat.a, 200, 900)), HintReason.score);
    expect(rules.explain(s, const RybkyAction.cast(Seat.a, 900, 1300)), HintReason.generic);
    for (final a in [const RybkyAction.cast(Seat.b, 7, 9), const RybkyAction.tick(3), const RybkyAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart and pond.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/pond.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
