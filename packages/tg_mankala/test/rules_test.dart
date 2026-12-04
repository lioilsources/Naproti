import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_mankala/tg_mankala.dart';

final rules = MankalaRules();

/// A state with the given [pits]; [turn] to move.
MankalaState at(List<int> pits, {Seat turn = Seat.a, MankalaConfig config = const MankalaConfig()}) {
  return MankalaState(config: config, pits: pits, turn: turn, plies: 0, over: false, winner: null, rng: 0);
}

List<GameEventType> types(MankalaState s, MankalaAction a) =>
    rules.events(s, a, rules.apply(s, a)).map((e) => e.type).toList();

void main() {
  test('start: 4 stones in each pit (junior 3), empty stores, A to move', () {
    final s = rules.init(const {}, 1);
    expect(s.pits, [4, 4, 4, 4, 4, 4, 0, 4, 4, 4, 4, 4, 4, 0]);
    expect(s.turn, Seat.a);
    expect(rules.legalActions(s, Seat.a).map((a) => a.pit), [0, 1, 2, 3, 4, 5]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(rules.init(const {'stones': 3}, 1).total, 36);
  });

  test('sowing goes counter-clockwise; the last stone in the own store gives an extra turn', () {
    final s = rules.init(const {}, 1);
    const a = MankalaAction(Seat.a, 2);
    final n = rules.apply(s, a);
    expect(n.pits, [4, 4, 0, 5, 5, 5, 1, 4, 4, 4, 4, 4, 4, 0]);
    expect(n.turn, Seat.a);
    final ev = rules.events(s, a, n);
    expect(ev.first.cells, [3, 4, 5, 6]);
    expect(ev.map((e) => e.type), [GameEventType.moved, GameEventType.scored, GameEventType.turnPassed]);
    expect(ev[1].detail, 'extra');
    expect(rules.explain(s, a), HintReason.score);
  });

  test('the opponent store is skipped', () {
    final s = at([0, 0, 0, 1, 0, 11, 0, 1, 1, 1, 1, 1, 1, 0]);
    final n = rules.apply(s, const MankalaAction(Seat.a, 5));
    // 6, 7..12, (13 skipped), 0, 1, 2, 3
    expect(n.pits, [1, 1, 1, 2, 0, 0, 1, 2, 2, 2, 2, 2, 2, 0]);
    expect(n.turn, Seat.b);
  });

  test('the last stone in an own empty pit takes the opposite pit; not when it is empty', () {
    final s = at([1, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4, 5, 4, 0]);
    const a = MankalaAction(Seat.a, 0);
    final n = rules.apply(s, a);
    expect(n.pits[1], 0);
    expect(n.pits[11], 0);
    expect(n.pits[storeA], 6);
    expect(types(s, a), [GameEventType.moved, GameEventType.captured, GameEventType.turnPassed]);
    expect(rules.events(s, a, n)[1].cells, [1, 11]);
    expect(rules.explain(s, a), HintReason.capture);

    final empty = at([1, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4, 0, 4, 0]);
    final m = rules.apply(empty, a);
    expect(m.pits[1], 1);
    expect(m.pits[storeA], 0);
  });

  test('seat B captures too, in seat A coordinates', () {
    final s = at([4, 4, 4, 4, 4, 4, 0, 1, 0, 4, 4, 4, 4, 0], turn: Seat.b);
    final n = rules.apply(s, const MankalaAction(Seat.b, 7));
    expect(n.pits[8], 0);
    expect(n.pits[4], 0);
    expect(n.pits[storeB], 5);
    expect(n.turn, Seat.a);
  });

  test('an empty side ends the game; the other side sweeps its pits into its store', () {
    final s = at([0, 0, 0, 0, 0, 1, 20, 0, 0, 3, 0, 2, 0, 22]);
    const a = MankalaAction(Seat.a, 5);
    final n = rules.apply(s, a);
    expect(n.over, isTrue);
    expect(n.pits, [0, 0, 0, 0, 0, 0, 21, 0, 0, 0, 0, 0, 0, 27]);
    expect(n.winner, Seat.b);
    expect(rules.toMove(n), isNull);
    expect(types(s, a).last, GameEventType.won);
    final r = rules.result(n)!;
    expect(r.toJson()['score'], {'a': 21, 'b': 27});
    expect(r.stars, 0);
  });

  test('timeout sweeps both sides and compares the stores', () {
    final s = at([1, 0, 0, 0, 0, 0, 23, 0, 0, 0, 0, 0, 1, 23]);
    final n = rules.apply(s, const MankalaAction.timeout());
    expect(n.over, isTrue);
    expect(n.winner, isNull);
    expect(rules.events(s, const MankalaAction.timeout(), n).single.type, GameEventType.draw);
    expect(rules.result(n)!.stars, 1);
  });

  test('illegal moves throw', () {
    final s = rules.init(const {}, 1);
    expect(() => rules.apply(s, const MankalaAction(Seat.b, 8)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const MankalaAction(Seat.a, 6)), throwsA(isA<IllegalAction>()));
    final e = at([0, 1, 1, 1, 1, 1, 0, 4, 4, 4, 4, 4, 4, 0]);
    expect(() => rules.apply(e, const MankalaAction(Seat.a, 0)), throwsA(isA<IllegalAction>()));
  });

  test('stars: a big win 3, a narrow win 2', () {
    expect(MankalaResult(Seat.a, 30, 18, 40, 10).stars, 3);
    expect(MankalaResult(Seat.a, 26, 22, 40, 10).stars, 2);
  });

  test('the AI takes a capture and an extra turn; plays for both seats', () {
    const shallow = MankalaConfig(aiDepth: [1, 1, 1, 1, 1], aiErrorPct: [0, 0, 0, 0, 0]);
    final s = at([1, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4, 9, 4, 0], config: shallow);
    expect(rules.aiAction(s, Seat.a, 5, Prng(1)).pit, 0);
    final x = at([0, 0, 0, 0, 2, 0, 0, 4, 4, 4, 4, 4, 4, 0], config: shallow);
    expect(rules.aiAction(x, Seat.a, 5, Prng(1)).pit, 4);
    final b = at([4, 4, 4, 4, 4, 4, 0, 4, 4, 4, 4, 0, 2, 0], turn: Seat.b);
    expect(rules.aiAction(b, Seat.b, 5, Prng(1)).pit, isIn([7, 8, 9, 10, 12]));
    for (final level in [1, 3, 5]) {
      final st = rules.init(const {}, 3);
      expect(rules.legalActions(st, Seat.a), contains(rules.aiAction(st, Seat.a, level, Prng(level))));
    }
  });

  test('AI against AI ends and keeps all stones', () {
    var s = rules.init(const {'stones': 3}, 5);
    final ai = {for (final seat in Seat.values) seat: seatAiPrng(5, seat)};
    while (!s.over && s.plies < 300) {
      s = rules.apply(s, rules.aiAction(s, s.turn, 2, ai[s.turn]!));
      expect(s.total, 36);
    }
    expect(s.over, isTrue);
    expect(s.store(Seat.a) + s.store(Seat.b), 36);
  });

  test('rules.dart imports no Flutter', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
  });
}
