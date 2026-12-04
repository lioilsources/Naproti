import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_machacek/tg_machacek.dart';

final rules = MachacekRules();

/// A state in [phase] with [holder] holding [roll] under the cup and [claim] to beat.
MachacekState at({
  Seat holder = Seat.a,
  MachacekPhase phase = MachacekPhase.answer,
  int roll = 0,
  int claim = 0,
  int livesA = 5,
  int livesB = 5,
}) => MachacekState(
  config: const MachacekConfig(),
  livesA: livesA,
  livesB: livesB,
  holder: holder,
  phase: phase,
  roll: roll,
  claim: claim,
  outcome: '',
  loser: null,
  turns: 0,
  winner: null,
  rng: 12345,
);

MachacekAction act(Seat s, MachacekOp op, [int v = 0]) => MachacekAction(s, op, v);

void main() {
  test('ranking: 31 lowest … 65, then doubles 11 … 66, 21 highest', () {
    expect(machacekOrder, hasLength(21));
    expect(machacekOrder.toSet(), hasLength(21));
    expect(rankOf(31), 0);
    expect(rankOf(65), 13);
    expect(rankOf(11), 14);
    expect(rankOf(66), 19);
    expect(rankOf(21), 20);
    expect(rankOf(0), -1);
    expect(rankOf(65) < rankOf(11), isTrue);
    expect(codeOf(1, 2), 21);
    expect(codeOf(3, 5), 53);
    expect(diceOf(53), (5, 3));
    // Every roll of two dice is one of the 21 codes.
    for (var d1 = 1; d1 <= 6; d1++) {
      for (var d2 = 1; d2 <= 6; d2++) {
        expect(machacekOrder, contains(codeOf(d1, d2)));
      }
    }
    expect(rollsAtLeast(0), 36);
    expect(rollsAtLeast(rankOf(11)), 8);
    expect(rollsAtLeast(rankOf(66)), 3);
    expect(rollsAtLeast(rankOf(21)), 2);
  });

  test('start: five lives each, A holds the cup and must roll', () {
    final s = rules.init(const {}, 1);
    expect((s.livesA, s.livesB, s.holder, s.phase), (5, 5, Seat.a, MachacekPhase.roll));
    expect(rules.legalActions(s, Seat.a), [act(Seat.a, MachacekOp.roll)]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    final r = rules.apply(s, act(Seat.a, MachacekOp.roll));
    expect(machacekOrder, contains(r.roll));
    expect(r.phase, MachacekPhase.claim);
    expect(rules.events(s, act(Seat.a, MachacekOp.roll), r).single.detail, isEmpty);
  });

  test('only higher claims are legal', () {
    final s = at(phase: MachacekPhase.claim, roll: 42, claim: 64);
    final claims = rules.legalActions(s, Seat.a).map((a) => a.v).toList();
    expect(claims, [65, 11, 22, 33, 44, 55, 66, 21]);
    expect(() => rules.apply(s, act(Seat.a, MachacekOp.claim, 63)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, act(Seat.a, MachacekOp.claim, 64)), throwsA(isA<IllegalAction>()));
    expect(rules.legalActions(at(phase: MachacekPhase.claim, roll: 42), Seat.a), hasLength(21));
  });

  test('believing passes the cup: the believer must roll and claim higher', () {
    final s = at(roll: 42, claim: 53);
    final n = rules.apply(s, act(Seat.b, MachacekOp.believe));
    expect((n.holder, n.phase, n.roll, n.claim), (Seat.b, MachacekPhase.roll, 0, 53));
    final rolled = rules.apply(n, act(Seat.b, MachacekOp.roll));
    expect(rolled.claim, 53);
    expect(rules.legalActions(rolled, Seat.b).first.v, 54);
  });

  test('doubt: a lie costs the claimer, the truth costs the doubter; the loser starts', () {
    final lie = rules.apply(at(roll: 42, claim: 53), act(Seat.b, MachacekOp.doubt));
    expect((lie.livesA, lie.livesB, lie.outcome, lie.holder), (4, 5, 'lie', Seat.a));
    final truth = rules.apply(at(roll: 53, claim: 53), act(Seat.b, MachacekOp.doubt));
    expect((truth.livesA, truth.livesB, truth.outcome, truth.holder), (5, 4, 'true', Seat.b));
    // A better roll than claimed is no lie.
    final better = rules.apply(at(roll: 11, claim: 65), act(Seat.b, MachacekOp.doubt));
    expect(better.livesB, 4);
    final ev = rules.events(at(roll: 11, claim: 65), act(Seat.b, MachacekOp.doubt), better).map((e) => e.type);
    expect(ev, [GameEventType.bluffCalled, GameEventType.missed, GameEventType.turnPassed]);
    // The next roll starts a fresh round.
    final next = rules.apply(truth, act(Seat.b, MachacekOp.roll));
    expect((next.claim, next.outcome, next.loser), (0, '', null));
  });

  test('Macháček: a true 21 doubted costs two lives, believing it costs one', () {
    final doubted = rules.apply(at(roll: 21, claim: 21), act(Seat.b, MachacekOp.doubt));
    expect(doubted.livesB, 3);
    final believed = rules.apply(at(roll: 42, claim: 21), act(Seat.b, MachacekOp.believe));
    expect((believed.livesB, believed.outcome, believed.holder, believed.revealed), (4, 'gave', Seat.b, false));
    expect(rules.view(believed, null)['roll'], 0); // the cup was never lifted
    final lie21 = rules.apply(at(roll: 66, claim: 21), act(Seat.b, MachacekOp.doubt));
    expect(lie21.livesA, 4);
  });

  test('the last life ends the game', () {
    final s = at(roll: 31, claim: 66, livesA: 1);
    final end = rules.apply(s, act(Seat.b, MachacekOp.doubt));
    expect(end.over, isTrue);
    expect(rules.result(end)!.toJson(), {
      'winner': 'b',
      'score': {'a': 0, 'b': 5},
      'stars': 0,
      'turns': 1,
    });
    expect(rules.events(s, act(Seat.b, MachacekOp.doubt), end).last.type, GameEventType.won);
    final t = rules.apply(rules.init(const {}, 1), const MachacekAction.timeout());
    expect(rules.result(t)!.toJson()['winner'], 'draw');
  });

  test('view hides the dice from everyone but the holder until the cup is lifted', () {
    for (var seed = 1; seed <= 30; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      while (!s.over) {
        final holder = s.holder;
        final hidden = s.phase == MachacekPhase.claim || s.phase == MachacekPhase.answer;
        if (hidden && !s.revealed) {
          expect(rules.view(s, holder)['roll'], s.roll);
          expect(rules.view(s, holder.other)['roll'], 0);
          expect(rules.view(s, null)['roll'], 0);
        }
        for (final v in [rules.view(s, Seat.a), rules.view(s, Seat.b), rules.view(s, null)]) {
          expect(v.containsKey('rng'), isFalse);
        }
        final m = rules.toMove(s)!;
        s = rules.apply(s, rules.aiAction(s, m, 3, ai[m]!));
        if (s.revealed) expect(rules.view(s, null)['roll'], s.roll);
      }
    }
  });

  test('the AI decides from its own view: the hidden dice do not change its answer', () {
    for (final claim in [31, 54, 65, 66, 21]) {
      final a = rules.aiAction(at(roll: 31, claim: claim), Seat.b, 5, Prng(9));
      final b = rules.aiAction(at(roll: 21, claim: claim), Seat.b, 5, Prng(9));
      expect(a, b);
    }
    expect(rules.aiAction(at(roll: 42, claim: 21), Seat.b, 5, Prng(1)).op, MachacekOp.doubt);
    expect(rules.aiAction(at(roll: 42, claim: 31), Seat.b, 5, Prng(1)).op, MachacekOp.believe);
    // A strong claimer tells the truth when it beats the claim (no bluff at level 1 and no error at 5 here).
    final c = at(phase: MachacekPhase.claim, roll: 55, claim: 43);
    expect(rules.aiAction(c, Seat.a, 5, Prng(3)).v, anyOf(55, 66));
    // A claimer that cannot beat lies one step higher.
    expect(rules.aiAction(at(phase: MachacekPhase.claim, roll: 31, claim: 64), Seat.a, 5, Prng(3)).v, 65);
  });

  test('AI against AI finishes with legal moves, the strong AI wins more', () {
    int winsA(int la, int lb) {
      var w = 0;
      for (var seed = 1; seed <= 60; seed++) {
        var s = rules.init(const {}, seed);
        final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
        var guard = 0;
        while (!s.over) {
          final m = rules.toMove(s)!;
          final a = rules.aiAction(s, m, m == Seat.a ? la : lb, ai[m]!);
          expect(rules.legalActions(s, m), contains(a));
          s = rules.apply(s, a);
          expect(++guard, lessThan(300));
        }
        if (s.winner == Seat.a) w++;
      }
      return w;
    }

    expect(winsA(5, 1), greaterThan(winsA(1, 5)));
  });

  test('actions round-trip through JSON', () {
    for (final a in [
      act(Seat.a, MachacekOp.roll),
      act(Seat.b, MachacekOp.claim, 44),
      act(Seat.a, MachacekOp.believe),
      act(Seat.b, MachacekOp.doubt),
      const MachacekAction.timeout(),
    ]) {
      expect(rules.actionFromJson(jsonDecode(jsonEncode(rules.actionToJson(a))) as Map<String, Object?>), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
