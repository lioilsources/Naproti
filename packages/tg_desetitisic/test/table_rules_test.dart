import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart';

const cfg = {
  'target': 5000,
  'maxRounds': 10,
  'aiBankAt': [250, 300, 350, 400, 450],
  'aiErrorPct': [40, 25, 10, 5, 0],
  'starMargins': [1500, 500],
};

/// Plays AI against AI from [s] until [stop] or the end; returns the states and actions in order.
List<(DesetitisicV2State, DesetitisicV2Action, DesetitisicV2State)> play(
  DesetitisicTable t,
  DesetitisicV2State s,
  int level, {
  bool Function(DesetitisicV2State prev, DesetitisicV2State next)? stop,
}) {
  final ai = {for (final seat in Seat.values) seat: seatAiPrng(level, seat)};
  final out = <(DesetitisicV2State, DesetitisicV2Action, DesetitisicV2State)>[];
  while (!s.over) {
    final seat = t.toMove(s)!;
    final a = t.aiAction(s, seat, level, ai[seat]!);
    expect(a.by, seat);
    expect(t.legalActions(s, seat), contains(a));
    final next = t.apply(s, a);
    out.add((s, a, next));
    if (stop != null && stop(s, next)) break;
    s = next;
    expect(out.length, lessThan(2000));
  }
  return out;
}

void main() {
  test('a turn: roll, keep, bank; events in order', () {
    final t = DesetitisicTable();
    final s0 = t.init(cfg, 42);
    expect(t.toMove(s0), Seat.a);
    expect(t.legalActions(s0, Seat.b), isEmpty);
    const roll = DesetitisicV2Action.roll(Seat.a);
    final s1 = t.apply(s0, roll);
    expect(s1.roll, [1, 5, 4, 3, 1, 1]);
    final e1 = t.events(s0, roll, s1).single;
    expect(e1.type, GameEventType.rolled);
    expect(e1.cells, [0, 1, 2, 3, 4, 5]);
    expect(e1.pieces, s1.roll);
    expect(e1.detail, 'special'); // three 1s = 1000
    const keep = DesetitisicV2Action.keep(Seat.a, [0, 1, 4, 5]);
    final s2 = t.apply(s1, keep);
    final e2 = t.events(s1, keep, s2).single;
    expect(e2.type, GameEventType.scored);
    expect(e2.cells, [0, 1, 4, 5]);
    expect(e2.pieces, [1050]);
    expect(s2.dice, 2);
    expect(t.explain(s1, keep), HintReason.score);
    const bank = DesetitisicV2Action.bank(Seat.a);
    final s3 = t.apply(s2, bank);
    expect(t.events(s2, bank, s3).map((e) => e.type), [GameEventType.scored, GameEventType.turnPassed]);
    expect(t.events(s2, bank, s3).first.pieces, [1050, 1050]);
    expect(t.explain(s2, bank), HintReason.safe);
    expect(s3.turn, Seat.b);
    expect(s3.score(Seat.a), 1050);
    expect(() => t.apply(s3, roll), throwsA(isA<IllegalAction>()));
    expect(t.view(s3, Seat.b).containsKey('rng'), isFalse);
  });

  test('a bust: the thrown dice, missed, turn passes', () {
    final t = DesetitisicTable();
    final steps = play(t, t.init(cfg, 5), 3, stop: (prev, next) => next.lastBust && !next.over);
    final (prev, a, next) = steps.last;
    expect(next.lastBust, isTrue);
    final thrown = thrownBy(prev);
    expect(thrown, hasLength(prev.dice));
    expect(selections(thrown), isEmpty);
    final ev = t.events(prev, a, next);
    expect(ev.map((e) => e.type), [GameEventType.rolled, GameEventType.missed, GameEventType.turnPassed]);
    expect(ev.first.pieces, thrown);
    expect(ev.first.detail, 'low');
    expect(ev[1].pieces, [prev.turnScore]);
    expect(next.turn, prev.turn.other);
    expect(next.turnScore, 0);
  });

  test('the AI plays either seat and finishes the game at every level', () {
    for (var level = 1; level <= 5; level++) {
      final t = DesetitisicTable();
      final steps = play(t, t.init(cfg, level * 17), level);
      final (prev, a, last) = steps.last;
      expect(last.over, isTrue);
      expect(t.events(prev, a, last).last.type, anyOf(GameEventType.won, GameEventType.draw));
      final r = t.result(last)!;
      expect(r.toJson()['score'], {'a': last.score(Seat.a), 'b': last.score(Seat.b)});
    }
  });

  test('junior plays to target_junior', () {
    final g = defaultTuning.games.desetitisic;
    final c = desetitisicConfig(g, junior: true);
    expect(c.target, g.targetJunior);
    expect(c.starMargins, g.starMarginsJunior);
    expect(desetitisicConfig(g).target, g.target);
    final t = DesetitisicTable();
    final steps = play(t, t.start(c, 9), 5);
    final last = steps.last.$3;
    final best = [last.score(Seat.a), last.score(Seat.b)].reduce((x, y) => x > y ? x : y);
    expect(best >= g.targetJunior || last.round > g.maxRounds, isTrue);
    expect(best, lessThan(g.target));
  });

  test('rules.dart and table_rules.dart import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/table_rules.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
