import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_domino/tg_domino.dart';

final rules = DominoRules();

/// A running round with the given hands, boneyard and line.
DominoState at({
  required List<int> a,
  required List<int> b,
  List<int> boneyard = const [],
  List<(int, int)> line = const [],
  Seat turn = Seat.a,
  int target = 3,
  bool open = false,
}) => DominoState(
  config: DominoConfig(target: target, open: open, aiErrorPct: const [0, 0, 0, 0, 0]),
  hands: {Seat.a: a, Seat.b: b},
  boneyard: boneyard,
  line: line,
  origin: 0,
  turn: turn,
  round: 0,
  wins: const {Seat.a: 0, Seat.b: 0},
  lacks: const {Seat.a: 0, Seat.b: 0},
  plays: 0,
  lastRound: null,
  over: false,
  winner: null,
  rng: 7,
);

int t(int x, int y) => dominoId(x, y);

void main() {
  test('tile ids run through the double-six set', () {
    expect(dominoTile(0), (0, 0));
    expect(dominoTile(1), (0, 1));
    expect(dominoTile(2), (1, 1));
    expect(dominoTile(27), (6, 6));
    for (var id = 0; id < dominoTiles; id++) {
      final (lo, hi) = dominoTile(id);
      expect(dominoId(hi, lo), id);
    }
  });

  test('the deal: 7 each, 14 in the boneyard, all 28 different; A starts', () {
    for (var seed = 1; seed < 10; seed++) {
      final s = rules.init(const {}, seed);
      expect(s.hands[Seat.a], hasLength(7));
      expect(s.hands[Seat.b], hasLength(7));
      expect(s.boneyard, hasLength(14));
      expect({...s.hands[Seat.a]!, ...s.hands[Seat.b]!, ...s.boneyard}, hasLength(28));
      expect(s.turn, Seat.a);
    }
  });

  test('tiles turn to match the end they go to', () {
    final s = at(a: [t(1, 3), t(2, 5)], b: [t(0, 0)], boneyard: [t(6, 6)], line: [(5, 3)]);
    expect(rules.legalActions(s, Seat.a), [
      DominoAction.play(Seat.a, t(1, 3), true),
      DominoAction.play(Seat.a, t(2, 5), false),
    ]);
    final left = rules.apply(s, DominoAction.play(Seat.a, t(2, 5), false));
    expect(left.line, [(2, 5), (5, 3)]);
    expect(left.origin, 1);
    expect(left.turn, Seat.b);
    final right = rules.apply(s, DominoAction.play(Seat.a, t(1, 3), true));
    expect(right.line, [(5, 3), (3, 1)]);
    expect(() => rules.apply(s, DominoAction.draw(Seat.a)), throwsA(isA<IllegalAction>()));
  });

  test('no fitting tile: draw while the boneyard lasts, then pass', () {
    final s = at(a: [t(0, 0)], b: [t(1, 1), t(4, 4)], boneyard: [t(2, 2), t(0, 6)], line: [(5, 6)], turn: Seat.b);
    expect(rules.legalActions(s, Seat.b), [DominoAction.draw(Seat.b)]);
    final d = rules.apply(s, DominoAction.draw(Seat.b));
    expect(d.hands[Seat.b], [t(1, 1), t(2, 2), t(4, 4)]);
    expect(d.turn, Seat.b);
    expect(d.lacks[Seat.b], (1 << 5) | (1 << 6));
    expect(rules.events(s, DominoAction.draw(Seat.b), d).first.detail, 'draw');
    final d2 = rules.apply(d, DominoAction.draw(Seat.b));
    expect(rules.legalActions(d2, Seat.b).first.op, DominoOp.play);

    final empty = at(a: [t(5, 5)], b: [t(1, 1), t(2, 2)], line: [(5, 6)], turn: Seat.b);
    expect(rules.legalActions(empty, Seat.b), [DominoAction.pass(Seat.b)]);
    expect(rules.apply(empty, DominoAction.pass(Seat.b)).turn, Seat.a);
  });

  test('the last tile wins the round, a new round is dealt and B starts it', () {
    final s = at(a: [t(3, 4)], b: [t(1, 1), t(2, 2)], boneyard: [t(0, 0)], line: [(5, 3)]);
    final a = DominoAction.play(Seat.a, t(3, 4), true);
    final n = rules.apply(s, a);
    expect(n.wins[Seat.a], 1);
    expect(n.round, 1);
    expect(n.turn, Seat.b);
    expect(n.line, isEmpty);
    expect(n.hands[Seat.a], hasLength(7));
    expect(n.lastRound!.toJson()['winner'], 'a');
    expect(n.lastRound!.toJson()['end'], 'out');
    expect(rules.events(s, a, n).map((e) => e.type), [
      GameEventType.matched,
      GameEventType.scored,
      GameEventType.turnPassed,
    ]);
  });

  test('a blocked round goes to fewer tiles, then fewer pips; the target ends the game', () {
    // After B's tile the ends are 6 and 2: nobody holds either, the boneyard is empty.
    final a = DominoAction.play(Seat.b, t(2, 6), true);
    final b = at(a: [t(0, 1), t(3, 3)], b: [t(0, 0), t(2, 6)], line: [(6, 6)], turn: Seat.b, target: 1);
    final n = rules.apply(b, a);
    expect(n.over, isTrue);
    expect(n.winner, Seat.b); // one tile against two
    expect(rules.result(n)!.toJson()['score'], {'a': 0, 'b': 1});
    expect(rules.events(b, a, n).map((e) => e.type), [
      GameEventType.matched,
      GameEventType.blocked,
      GameEventType.scored,
      GameEventType.won,
    ]);
  });

  test('timeout: more rounds, then fewer tiles', () {
    final s = at(a: [t(0, 1)], b: [t(0, 0), t(2, 6)], line: [(6, 6)]);
    final n = rules.apply(s, const DominoAction.timeout());
    expect(n.winner, Seat.a);
    expect(rules.result(n)!.stars, 3);
    final level = rules.apply(at(a: [t(0, 1)], b: [t(2, 3)]), const DominoAction.timeout());
    expect(level.winner, Seat.a); // equal count, fewer pips
    expect(rules.result(level)!.stars, 3);
  });

  test('view hides the other hand and the boneyard; open shows both hands', () {
    for (var seed = 1; seed < 20; seed++) {
      final s = rules.init(const {}, seed);
      for (final seat in Seat.values) {
        final v = rules.view(s, seat);
        final hands = v['hands'] as Map;
        expect(hands[seat.id], s.hands[seat]);
        expect(hands[seat.other.id], List.filled(7, -1));
        expect(v['boneyard'], 14);
        expect(v.containsKey('rng'), isFalse);
        final other = s.hands[seat.other]!.toSet()..addAll(s.boneyard);
        final shown = (hands[seat.id] as List).toSet();
        expect(shown.intersection(other), isEmpty);
      }
      expect(((rules.view(s, null)['hands'] as Map)['a'] as List).every((x) => x == -1), isTrue);
    }
    final open = rules.init(const {'open': true}, 3);
    expect((rules.view(open, Seat.a)['hands'] as Map)['b'], open.hands[Seat.b]);
  });

  test('the AI plays the heaviest tile', () {
    final s = at(a: [t(1, 2), t(5, 6)], b: [t(0, 0)], boneyard: [t(4, 4)], line: [(2, 6)]);
    expect(rules.aiAction(s, Seat.a, 2, Prng(1)), DominoAction.play(Seat.a, t(5, 6), true));
  });

  test('AI against AI always finishes; level 5 beats level 1', () {
    var strong = 0;
    for (var seed = 1; seed <= 40; seed++) {
      var s = rules.init(const {}, seed);
      final ai = {for (final p in Seat.values) p: seatAiPrng(seed, p)};
      var guard = 0;
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
        expect(++guard, lessThan(1000));
      }
      if (s.winner == Seat.a) strong++;
    }
    expect(strong, greaterThan(24));
  });

  test('the line layout stays on the table without overlaps, both arms', () {
    for (final origin in [0, 13, 26]) {
      final lay = LineLayout(400, 12, List.filled(27, (1, 1)), origin);
      final r = [for (final s in lay.slots) s.rect];
      expect(r, hasLength(27));
      for (var i = 0; i < r.length; i++) {
        expect((Offset.zero & const Size(400, 400)).contains(r[i].topLeft), isTrue);
        expect(r[i].right <= 400 && r[i].bottom <= 400, isTrue);
        for (var j = i + 1; j < r.length; j++) {
          expect(r[i].overlaps(r[j]), isFalse, reason: '$origin: $i $j');
        }
      }
    }
  });

  test('the rules import neither Flutter nor dart:ui', () {
    for (final f in ['lib/src/rules.dart', 'lib/src/model.dart', 'lib/src/ai.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
