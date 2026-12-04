import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_zebriky/tg_zebriky.dart';

final rules = ZebrikyRules();

/// A running state with figures on [pos], [turn] to move, the given layout and die.
ZebrikyState at(
  List<int> pos, {
  Seat turn = Seat.a,
  int faces = 6,
  bool bounce = false,
  List<int> layout = const [],
  int seed = 1,
}) {
  final s0 = rules.init({
    'faces': faces,
    'bounce': bounce,
    'layouts': [layout],
  }, seed);
  return ZebrikyState(
    config: s0.config,
    pos: pos,
    turn: turn,
    plies: 2,
    last: 0,
    layout: 0,
    over: false,
    winner: null,
    rng: s0.rng,
  );
}

/// The face the next roll of [s] shows.
int nextFace(ZebrikyState s) => 1 + Prng(s.rng).nextInt(s.config.faces);

/// A state whose next roll shows [face] (searching seeds).
ZebrikyState rolling(
  int face,
  List<int> pos, {
  Seat turn = Seat.a,
  int faces = 6,
  bool bounce = false,
  List<int> layout = const [],
}) {
  for (var seed = 1; ; seed++) {
    final s = at(pos, turn: turn, faces: faces, bounce: bounce, layout: layout, seed: seed);
    if (nextFace(s) == face) return s;
  }
}

List<GameEventType> types(ZebrikyState s, ZebrikyAction a, ZebrikyState n) =>
    rules.events(s, a, n).map((e) => e.type).toList();

void main() {
  test('start: both figures in their nests, A to move, the layout varies with the seed', () {
    final layouts = <int>{};
    for (var seed = 1; seed <= 30; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.pos, [0, 0]);
      expect(s.turn, Seat.a);
      expect(s.last, 0);
      layouts.add(s.layout);
    }
    expect(layouts, {0, 1, 2});
  });

  test('each die rolls only its own faces and every face comes up', () {
    for (final faces in [4, 6, 8]) {
      final seen = <int>{};
      for (var seed = 1; seed <= 200; seed++) {
        final s = rules.apply(rules.init({'faces': faces}, seed), const ZebrikyAction.roll(Seat.a));
        seen.add(s.last);
        expect(s.pos[0], inInclusiveRange(1, 50));
      }
      expect(seen, {for (var f = 1; f <= faces; f++) f});
    }
    expect(() => rules.init({'faces': 10}, 1), throwsArgumentError);
  });

  test('a plain roll walks the face and passes the turn', () {
    final s = rolling(3, [10, 0]);
    const a = ZebrikyAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.pos, [13, 0]);
    expect(n.turn, Seat.b);
    expect(n.plies, 3);
    expect(types(s, a, n), [GameEventType.rolled, GameEventType.moved, GameEventType.turnPassed]);
    expect(rules.events(s, a, n)[1].cells, [10, 13]);
  });

  test('a ladder lifts, a snake slides down', () {
    final up = rolling(2, [0, 10], turn: Seat.b, layout: const [12, 30, 20, 5]);
    const b = ZebrikyAction.roll(Seat.b);
    final n = rules.apply(up, b);
    expect(n.pos, [0, 30]);
    final ev = rules.events(up, b, n);
    expect(ev.map((e) => e.type), [
      GameEventType.rolled,
      GameEventType.moved,
      GameEventType.promoted,
      GameEventType.turnPassed,
    ]);
    expect(ev[2].cells, [12, 30]);
    expect(ev[2].detail, 'ladder');

    final down = rolling(4, [16, 0], layout: const [12, 30, 20, 5]);
    const a = ZebrikyAction.roll(Seat.a);
    final m = rules.apply(down, a);
    expect(m.pos, [5, 0]);
    final ev2 = rules.events(down, a, m);
    expect(ev2[2].type, GameEventType.missed);
    expect(ev2[2].cells, [20, 5]);
    expect(ev2[2].detail, 'snake');
  });

  test('overshooting the finish still wins by default', () {
    final s = rolling(6, [47, 30]);
    const a = ZebrikyAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.pos, [50, 30]);
    expect(n.over, isTrue);
    expect(n.winner, Seat.a);
    expect(rules.toMove(n), isNull);
    expect(types(s, a, n).last, GameEventType.won);
    final r = rules.result(n)!;
    expect(r.toJson()['score'], {'a': 50, 'b': 30});
    expect(r.stars, 3);
    expect(() => rules.apply(n, const ZebrikyAction.roll(Seat.b)), throwsA(isA<IllegalAction>()));
  });

  test('with bounce an overshoot bounces back and may land on a snake', () {
    final s = rolling(5, [47, 0], bounce: true, layout: const [48, 33]);
    const a = ZebrikyAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.pos, [33, 0]); // 47 + 5 = 52 → 48 → snake to 33
    expect(n.over, isFalse);
    final ev = rules.events(s, a, n);
    expect(ev[1].detail, 'bounce');
    expect(ev[1].cells, [47, 48]);
    expect(ev[2].type, GameEventType.missed);
    expect(ZebrikyBoard.walkFields(47, 48, bounced: true), [48, 49, 50, 49, 48]);

    final exact = rolling(3, [47, 0], bounce: true);
    expect(rules.apply(exact, a).winner, Seat.a);
  });

  test('nearWin when the finish comes into reach of the die', () {
    final s = rolling(4, [40, 0]);
    const a = ZebrikyAction.roll(Seat.a);
    final n = rules.apply(s, a);
    expect(n.pos[0], 44);
    expect(types(s, a, n), contains(GameEventType.nearWin));
    final again = rolling(1, [45, 0]);
    final n2 = rules.apply(again, a);
    expect(types(again, a, n2), isNot(contains(GameEventType.nearWin)));
  });

  test('only the seat to move rolls; the AI just rolls', () {
    final s = rules.init(const {}, 7);
    expect(rules.legalActions(s, Seat.a), [const ZebrikyAction.roll(Seat.a)]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(() => rules.apply(s, const ZebrikyAction.roll(Seat.b)), throwsA(isA<IllegalAction>()));
    for (var level = 1; level <= 5; level++) {
      expect(rules.aiAction(s, Seat.a, level, Prng(level)), const ZebrikyAction.roll(Seat.a));
    }
    expect(() => rules.aiAction(s, Seat.b, 3, Prng(1)), throwsA(isA<IllegalAction>()));
  });

  test('timeout: the figure further on wins, equal fields are a draw', () {
    final lead = rules.apply(at([12, 20]), const ZebrikyAction.timeout());
    expect(lead.winner, Seat.b);
    expect(rules.result(lead)!.stars, 1);
    final tie = at([12, 12]);
    final d = rules.apply(tie, const ZebrikyAction.timeout());
    expect(rules.result(d)!.toJson()['winner'], 'draw');
    expect(rules.result(d)!.stars, 2);
    expect(types(tie, const ZebrikyAction.timeout(), d), [GameEventType.draw]);
  });

  test('every game ends and the layouts are valid', () {
    for (final faces in [4, 6, 8]) {
      for (var seed = 1; seed <= 20; seed++) {
        var s = rules.init({'faces': faces, 'bounce': seed.isEven}, seed);
        var guard = 0;
        while (!s.over) {
          s = rules.apply(s, rules.aiAction(s, s.turn, 3, Prng(seed)));
          expect(++guard, lessThan(600));
        }
        expect(s.pos[s.winner!.index], 50);
      }
    }
    expect(() => ZebrikyConfig.jumpsOf(const [5, 10, 10, 2]), throwsArgumentError); // ends on a jump
    expect(() => ZebrikyConfig.jumpsOf(const [50, 10]), throwsArgumentError);
  });

  test('view hides the rng and carries the die and the jumps; actions round-trip', () {
    final s = rules.init(const {}, 3);
    final v = rules.view(s, null);
    expect(v.containsKey('rng'), isFalse);
    expect(v['faces'], 6);
    expect(v['jumps'], s.config.layouts[s.layout]);
    for (final a in [const ZebrikyAction.roll(Seat.b), const ZebrikyAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
