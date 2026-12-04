import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_clovece/tg_clovece.dart';

final rules = CloveceRules();

/// The first rng state whose next roll is [v].
int rngFor(int v, {int skip = 0}) {
  var found = 0;
  for (var x = 1; ; x++) {
    if (Prng(x).nextInt(6) + 1 == v && found++ == skip) return x;
  }
}

/// A state with the given figures; [turn] to move, phase roll unless [roll] is given.
CloveceState at(
  List<int> a,
  List<int> b, {
  Seat turn = Seat.a,
  int roll = 0,
  int sixes = 0,
  int tries = 0,
  int rng = 1,
}) => CloveceState(
  config: CloveceConfig(figures: a.length),
  a: a,
  b: b,
  turn: turn,
  moving: roll > 0,
  roll: roll,
  sixes: sixes,
  tries: tries,
  plies: 0,
  over: false,
  winner: null,
  rng: rng,
);

List<int> movers(CloveceState s) => [for (final a in rules.legalActions(s, s.turn)) a.piece];

void main() {
  test('start: every figure at home, A rolls first', () {
    final s = rules.init(const {'figures': 2}, 5);
    expect(s.a, [-1, -1]);
    expect(s.b, [-1, -1]);
    expect(rules.legalActions(s, Seat.a), [const CloveceAction.roll(Seat.a)]);
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(rules.view(s, null).containsKey('rng'), isFalse);
  });

  test('the cross: a closed loop of 40 squares, B is A turned by 180°, nothing overlaps', () {
    final cells = <int>{};
    for (var i = 0; i < trackLen; i++) {
      final c = trackCell(i), n = trackCell(i + 1);
      expect((c ~/ 11 - n ~/ 11).abs() + (c % 11 - n % 11).abs(), 1);
      expect(trackCell(i + 20), 120 - c);
      expect(cells.add(c), isTrue);
    }
    for (final seat in Seat.values) {
      for (var i = 0; i < 4; i++) {
        expect(cells.add(cellOf(seat, i, -1)), isTrue);
      }
      for (var p = trackLen; p <= lastProgress; p++) {
        expect(cells.add(cellOf(seat, 0, p)), isTrue);
      }
    }
    expect(cellOf(Seat.a, 0, 0), 10 * 11 + 4);
    expect(cellOf(Seat.b, 0, 0), 120 - (10 * 11 + 4));
  });

  test('a six enters the first figure from home; the own start blocks it', () {
    expect(movers(at([-1, -1, 5, -1], [-1, -1, -1, -1], roll: 6)), [0, 2]);
    expect(movers(at([-1, -1, 5, -1], [-1, -1, -1, -1], roll: 3)), [2]);
    expect(movers(at([-1, 0, -1, -1], [-1, -1, -1, -1], roll: 6)), [1]);
  });

  test('landing on an opponent sends it home', () {
    final s = at([3, -1], [24, -1], roll: 1); // B's 24 is absolute square 4
    final n = rules.apply(s, const CloveceAction.move(Seat.a, 0));
    expect(n.a, [4, -1]);
    expect(n.b, [-1, -1]);
    final ev = rules.events(s, const CloveceAction.move(Seat.a, 0), n).map((e) => e.type).toList();
    expect(ev, [GameEventType.moved, GameEventType.captured, GameEventType.turnPassed]);
    expect(rules.explain(s, const CloveceAction.move(Seat.a, 0)), HintReason.capture);
  });

  test('into the goal only by the exact roll; an own figure blocks, jumping over is fine', () {
    expect(movers(at([42, 30], [-1, -1], roll: 2)), [1]);
    expect(movers(at([42, 37], [-1, -1], roll: 5)), isEmpty); // 37 + 5 lands on the own 42
    expect(movers(at([43, 39], [-1, -1], roll: 3)), [1]); // over 40, 41 to 42
    expect(movers(at([43, 39], [-1, -1], roll: 4)), isEmpty);
  });

  test('a six rolls again, the third six in a row does not', () {
    final s = at([10, -1], [-1, -1], roll: 6, sixes: 1);
    final n = rules.apply(s, const CloveceAction.move(Seat.a, 0));
    expect(n.turn, Seat.a);
    expect(n.moving, isFalse);
    final third = rules.apply(at([10, -1], [-1, -1], roll: 6, sixes: 3), const CloveceAction.move(Seat.a, 0));
    expect(third.turn, Seat.b);
    expect(third.sixes, 0);
  });

  test('three tries for a six when nothing else can move, then the turn passes', () {
    var s = at([-1, -1], [-1, -1], rng: rngFor(2));
    s = rules.apply(s, const CloveceAction.roll(Seat.a));
    expect(s.turn, Seat.a);
    expect(s.tries, 1);
    final ev = rules.events(at([-1, -1], [-1, -1], rng: rngFor(2)), const CloveceAction.roll(Seat.a), s);
    expect(ev.map((e) => e.type), [GameEventType.rolled, GameEventType.missed]);
    final last = rules.apply(at([-1, -1], [-1, -1], tries: 2, rng: rngFor(2)), const CloveceAction.roll(Seat.a));
    expect(last.turn, Seat.b);
    // With a figure out there is only one roll.
    final one = rules.apply(at([42, -1], [-1, -1], rng: rngFor(5)), const CloveceAction.roll(Seat.a));
    expect(one.turn, Seat.b);
  });

  test('a roll with a move waits for the figure; the AI rolls without using its stream', () {
    final s = rules.apply(at([5, -1], [-1, -1], rng: rngFor(3)), const CloveceAction.roll(Seat.a));
    expect(s.moving, isTrue);
    expect(s.roll, 3);
    final ai = Prng(9);
    expect(rules.aiAction(at([5, -1], [-1, -1]), Seat.a, 3, ai), const CloveceAction.roll(Seat.a));
    expect(ai.state, Prng(9).state);
  });

  test('AI: capture before entering before advancing', () {
    final s = at([-1, 10, 2], [24, -1, -1], roll: 6); // B's 24 is absolute 4: nothing to capture, entering wins
    expect(rules.aiAction(s, Seat.a, 5, Prng(1)), const CloveceAction.move(Seat.a, 0));
    final cap = at([-1, 10, 2], [28, -1, -1], roll: 6); // B's 28 is absolute 8 = A's 2 + 6
    expect(rules.aiAction(cap, Seat.a, 5, Prng(1)), const CloveceAction.move(Seat.a, 2));
  });

  test('the last figure in the goal wins; timeout counts figures in the goal, then steps', () {
    final s = at([43, 41], [-1, -1], roll: 1);
    final n = rules.apply(s, const CloveceAction.move(Seat.a, 1));
    expect(n.over, isTrue);
    expect(n.winner, Seat.a);
    final r = rules.result(n)!;
    expect((r.scoreA, r.scoreB, r.stars), (2, 0, 3));
    expect(rules.events(s, const CloveceAction.move(Seat.a, 1), n).last.type, GameEventType.won);

    final t = rules.apply(at([40, 5], [41, 2]), const CloveceAction.timeout());
    expect(t.winner, Seat.a);
    final d = rules.apply(at([40, 5], [40, 5]), const CloveceAction.timeout());
    expect(d.over, isTrue);
    expect(rules.result(d)!.winner, isNull);
  });

  test('random AI games end and stay legal', () {
    for (var seed = 1; seed <= 30; seed++) {
      var s = rules.init({'figures': seed.isEven ? 2 : 4}, seed);
      final ai = {for (final x in Seat.values) x: seatAiPrng(seed, x)};
      while (!s.over && s.plies < 3000) {
        final a = rules.aiAction(s, s.turn, 1 + seed % 5, ai[s.turn]!);
        expect(rules.legalActions(s, s.turn), contains(a));
        s = rules.apply(s, a);
      }
      expect(s.over, isTrue);
    }
  });

  test('rules do not import Flutter', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/model.dart']) {
      expect(File(f).readAsStringSync().contains('package:flutter'), isFalse);
    }
  });
}
