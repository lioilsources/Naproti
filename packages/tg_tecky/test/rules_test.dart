import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_tecky/tg_tecky.dart';

final rules = TeckyRules();

/// Plays [edges] in turn order from a fresh [size] × [size] game.
TeckyState play(List<int> edges, {int size = 2}) {
  var s = rules.init({'size': size}, 1);
  for (final e in edges) {
    s = rules.apply(s, TeckyAction(s.turn, e));
  }
  return s;
}

List<GameEventType> typesOf(TeckyState prev, int edge) {
  final a = TeckyAction(prev.turn, edge);
  return rules.events(prev, a, rules.apply(prev, a)).map((e) => e.type).toList();
}

void main() {
  test('indexing: horizontal lines first, then vertical; each box has four sides', () {
    final g = TeckyGrid(4);
    expect(g.edgeCount, 40);
    expect(g.boxEdges[0], [0, 4, 20, 21]);
    expect(g.boxEdges[15], [15, 19, 38, 39]);
    expect(g.dots(0), ((0, 0), (0, 1)));
    expect(g.dots(20), ((0, 0), (1, 0)));
    expect(g.edgeBoxes[4], [0, 4]); // an inner line borders two boxes
    expect(g.edgeBoxes[20], [0]); // a border line one
  });

  test('start: empty grid, A to move, every line is legal in ascending order', () {
    final s = rules.init(const {'size': 3}, 7);
    expect(s.lines, '.' * 24);
    expect(s.boxes, '.' * 9);
    expect(s.turn, Seat.a);
    expect(rules.legalActions(s, Seat.a).map((a) => a.edge), List.generate(24, (i) => i));
    expect(rules.legalActions(s, Seat.b), isEmpty);
    expect(() => rules.init(const {'size': 6}, 1), throwsArgumentError);
  });

  test('a line without a box passes the turn; a drawn line or the wrong seat is illegal', () {
    final s = play([0]);
    expect(s.turn, Seat.b);
    expect(s.lines[0], 'a');
    expect(() => rules.apply(s, const TeckyAction(Seat.b, 0)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const TeckyAction(Seat.a, 1)), throwsA(isA<IllegalAction>()));
  });

  test('closing a box scores it and keeps the turn', () {
    // 2 × 2: box 0 = lines 0, 2, 6, 7.
    final prev = play([0, 6, 2]);
    expect(prev.turn, Seat.b);
    final next = rules.apply(prev, const TeckyAction(Seat.b, 7));
    expect(next.boxes, 'b...');
    expect(next.turn, Seat.b);
    expect(typesOf(prev, 7), [GameEventType.moved, GameEventType.scored]);
    expect(rules.explain(prev, const TeckyAction(Seat.b, 7)), HintReason.score);
  });

  test('one line can close two boxes', () {
    // 2 × 2: boxes 0 and 1 share line 7; draw their other six sides first.
    final prev = play([0, 1, 2, 3, 6, 8]);
    final next = rules.apply(prev, TeckyAction(prev.turn, 7));
    expect(next.boxes.substring(0, 2), prev.turn.id * 2);
    final ev = rules.events(prev, TeckyAction(prev.turn, 7), next);
    expect(ev.where((e) => e.type == GameEventType.scored).map((e) => e.cells.single), [0, 1]);
  });

  test('the last line ends the game; more boxes wins, stars for A by margin', () {
    var s = rules.init(const {'size': 2}, 1);
    final ai = {for (final seat in Seat.values) seat: seatAiPrng(1, seat)};
    while (!s.over) {
      s = rules.apply(s, rules.aiAction(s, s.turn, 3, ai[s.turn]!));
    }
    final r = rules.result(s)!;
    expect(r.scoreA + r.scoreB, 4);
    expect(s.lines.contains('.'), isFalse);
    expect(TeckyResult(4, 0, 2, 4).stars, 3);
    expect(TeckyResult(3, 1, 2, 4).stars, 2);
    expect(TeckyResult(2, 2, 2, 4).stars, 1);
    expect(TeckyResult(2, 2, 2, 4).winner, isNull);
    expect(TeckyResult(1, 3, 2, 4).stars, 0);
  });

  test('timeout: whoever has more boxes wins', () {
    final prev = play([0, 6, 2, 7]); // B closed box 0
    final s = rules.apply(prev, const TeckyAction.timeout());
    expect(rules.result(s)!.winner, Seat.b);
    expect(rules.events(prev, const TeckyAction.timeout(), s).single.type, GameEventType.won);
  });

  test('AI takes a free box and avoids giving a third side when it can', () {
    final prev = play([0, 6, 2]); // B can close box 0 with line 7
    for (var level = 1; level <= 5; level++) {
      // No random move: error 0 everywhere.
      final s = TeckyState(
        config: const TeckyConfig(size: 2, aiErrorPct: [0, 0, 0, 0, 0]),
        lines: prev.lines,
        boxes: prev.boxes,
        turn: prev.turn,
        plies: prev.plies,
        over: false,
        winner: null,
        rng: 0,
      );
      expect(rules.aiAction(s, Seat.b, level, Prng(level)).edge, 7);
    }
    // 3 × 3 with one line drawn: level 2+ never gives a box its third side.
    final s3 = rules.init(const {
      'size': 3,
      'aiErrorPct': [0, 0, 0, 0, 0],
    }, 1);
    final an = TeckyAnalysis(s3.grid);
    var s = s3;
    for (var i = 0; i < 6; i++) {
      final a = rules.aiAction(s, s.turn, 3, Prng(i + 1));
      expect(an.isSafe(s.mask, a.edge), isTrue);
      s = rules.apply(s, a);
    }
  });

  test('double deal: with long chains left, level 4 leaves the last two boxes', () {
    // 4 × 4: every horizontal line drawn, so each row is a chain of four boxes open at both borders.
    // B opened row 0 with its left border (line 20); A to move. Vertical lines of row 0: 20–24.
    final g = TeckyGrid(4);
    final lines = [for (var e = 0; e < g.edgeCount; e++) g.isHorizontal(e) || e == 20 ? 'b' : '.'];
    final an = TeckyAnalysis(g);
    var s = TeckyState(
      config: const TeckyConfig(size: 4, aiErrorPct: [0, 0, 0, 0, 0], aiSearchEdges: [0, 0, 0, 0, 0]),
      lines: lines.join(),
      boxes: '.' * 16,
      turn: Seat.a,
      plies: 0,
      over: false,
      winner: null,
      rng: 0,
    );
    expect(an.safeEdges(s.mask), isEmpty);
    for (final e in [21, 22]) {
      expect(rules.aiAction(s, Seat.a, 4, Prng(1)).edge, e); // three or more boxes left in the chain: take
      s = rules.apply(s, TeckyAction(Seat.a, e));
    }
    // Two boxes left and three chains of four behind them: decline with 24, the opponent must open the next row.
    expect(rules.aiAction(s, Seat.a, 4, Prng(1)).edge, 24);
    expect(rules.aiAction(s, Seat.a, 3, Prng(1)).edge, 23);
    // The exact search agrees: keeping control is worth more than the two boxes.
    final search = TeckySearch(an, 200000);
    expect(search.best(s.mask), 24);
    expect(search.move(s.mask, 24), greaterThan(search.move(s.mask, 23)));
  });

  test('AI against AI always finishes; level 5 beats level 1', () {
    var wins = 0;
    for (var seed = 1; seed <= 8; seed++) {
      var s = rules.init(const {'size': 3}, seed);
      final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
      var guard = 0;
      while (!s.over) {
        final seat = rules.toMove(s)!;
        final a = rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!);
        expect(rules.legalActions(s, seat), contains(a));
        s = rules.apply(s, a);
        expect(++guard, lessThanOrEqualTo(24));
      }
      if (s.winner == Seat.a) wins++;
    }
    expect(wins, greaterThanOrEqualTo(7));
  });

  test('rules.dart, ai.dart and grid.dart import neither Flutter nor dart:ui', () {
    for (final f in ['rules', 'ai', 'grid']) {
      final src = File('lib/src/$f.dart').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    }
  });
}
