import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_sachy/tg_sachy.dart';

final rules = SachyRules();

/// An 8 × 8 board with the given pieces, seat A to move.
SachyState at(Map<int, String> pieces, {bool junior = false}) {
  final b = List.filled(junior ? 30 : 64, '.');
  pieces.forEach((sq, ch) => b[sq] = ch);
  return rules.init({'start': b.join(), 'junior': junior}, 1);
}

List<int> targets(SachyState s, int from) => [
  for (final a in rules.legalActions(s, s.turn))
    if (a.from == from) a.to,
];

SachyState play(SachyState s, List<(int, int)> moves) {
  for (final (f, t) in moves) {
    s = rules.apply(s, SachyAction(s.turn, f, t));
  }
  return s;
}

void main() {
  test('perft of the start position: 20, 400, 8902', () {
    final p = rules.init(const {}, 1).pos;
    expect([perft(p, 1), perft(p, 2), perft(p, 3)], [20, 400, 8902]);
  });

  test('perft of a castling and en passant position (Kiwipete): 48, 2039', () {
    final s = at({
      0: 'r', 4: 'k', 7: 'r', 8: 'p', 10: 'p', 11: 'p', 12: 'q', 13: 'p', 14: 'b', //
      16: 'b', 17: 'n', 20: 'p', 21: 'n', 22: 'p', 27: 'P', 28: 'N', 33: 'p', 36: 'P', //
      42: 'N', 45: 'Q', 47: 'p', 48: 'P', 49: 'P', 50: 'P', 51: 'B', 52: 'B', 53: 'P', 54: 'P', 55: 'P', //
      56: 'R', 60: 'K', 63: 'R',
    });
    expect(rules.stateToJson(s)['castle'], 'KQkq');
    expect([perft(s.pos, 1), perft(s.pos, 2)], [48, 2039]);
  });

  test('junior: 5 × 6 Gardner-like start, no double step, no castling', () {
    final s = rules.init(const {'junior': true}, 1);
    expect(s.board, 'rnbqkppppp..........PPPPPRNBQK');
    expect(targets(s, 22), [17]);
    expect(rules.stateToJson(s)['castle'], '-');
    expect(perft(s.pos, 1), 7);
  });

  test('castling: short and long, not through an attacked square, not out of check', () {
    final s = at({60: 'K', 56: 'R', 63: 'R', 4: 'k'});
    expect(targets(s, 60), containsAll([58, 62]));
    final short = rules.apply(s, const SachyAction(Seat.a, 60, 62));
    expect(short.board[62], 'K');
    expect(short.board[61], 'R');
    expect(short.board[63], '.');
    expect(rules.stateToJson(short)['castle'], '-');
    expect(rules.events(s, const SachyAction(Seat.a, 60, 62), short).first.cells, [60, 62, 63, 61]);

    expect(targets(at({60: 'K', 63: 'R', 4: 'k', 5: 'r'}), 60), isNot(contains(62))); // f1 attacked
    expect(targets(at({60: 'K', 63: 'R', 56: 'R', 0: 'k', 4: 'r'}), 60), isNot(anyOf(contains(62), contains(58))));
    // A rook move loses that side only.
    final rookMoved = play(s, [(63, 55), (4, 3)]);
    expect(rules.stateToJson(rookMoved)['castle'], 'Q');
  });

  test('en passant right after the double step only', () {
    var s = play(rules.init(const {}, 1), [(52, 36), (8, 16), (36, 28), (11, 27)]);
    expect(s.ep, 19);
    expect(targets(s, 28), contains(19));
    final ep = rules.apply(s, const SachyAction(Seat.a, 28, 19));
    expect(ep.board[27], '.');
    final ev = rules.events(s, const SachyAction(Seat.a, 28, 19), ep);
    expect(ev[1].type, GameEventType.captured);
    expect(ev[1].cells, [27]);
    expect(rules.explain(s, const SachyAction(Seat.a, 28, 19)), HintReason.capture);
    s = play(s, [(48, 40), (16, 24)]); // the chance is gone
    expect(targets(s, 28), isNot(contains(19)));
  });

  test('a pawn on the last row becomes a queen and gives check', () {
    final s = at({0: 'k', 12: 'P', 60: 'K'});
    const a = SachyAction(Seat.a, 12, 4);
    final next = rules.apply(s, a);
    expect(next.board[4], 'Q');
    expect(rules.events(s, a, next).map((e) => e.type), [
      GameEventType.moved,
      GameEventType.promoted,
      GameEventType.threatened,
      GameEventType.turnPassed,
    ]);
    expect(rules.explain(s, a), HintReason.threat);
  });

  test('a move into check is illegal; a pinned piece stays', () {
    final s = at({60: 'K', 52: 'N', 4: 'r', 0: 'k'});
    expect(targets(s, 52), isEmpty);
    expect(() => rules.apply(s, const SachyAction(Seat.a, 52, 37)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, const SachyAction(Seat.b, 4, 5)), throwsA(isA<IllegalAction>()));
  });

  test('mate wins with three stars, stalemate is a draw', () {
    final mate = play(rules.init(const {}, 1), [(52, 36), (12, 28), (61, 34), (1, 18), (59, 31), (6, 21), (31, 13)]);
    expect(mate.winner, Seat.a);
    expect(rules.result(mate)!.toJson(), {
      'winner': 'a',
      'score': {'a': 1, 'b': 0},
      'stars': 3,
      'plies': 7,
      'reason': 'mate',
    });
    final stale = play(at({0: 'k', 17: 'K', 34: 'Q'}), [(34, 10)]);
    expect(stale.end, SachyEnd.stalemate);
    expect(rules.result(stale)!.winner, isNull);
  });

  test('draws: threefold repetition, the 50-move rule, bare kings', () {
    final knights = [(62, 45), (6, 21), (45, 62), (21, 6)];
    final rep = play(rules.init(const {}, 1), [...knights, ...knights]);
    expect(rep.end, SachyEnd.repetition);
    var fifty = rules.init({'drawHalfmoves': 4}, 1);
    fifty = play(fifty, [(62, 45), (6, 21), (45, 30), (21, 36)]);
    expect(fifty.end, SachyEnd.fifty);
    final bare = play(at({0: 'k', 9: 'Q', 60: 'K'}), []);
    expect(bare.over, isFalse);
    final taken = rules.apply(rules.apply(bare, const SachyAction(Seat.a, 60, 59)), const SachyAction(Seat.b, 0, 9));
    expect(taken.end, SachyEnd.material);
  });

  test('timeout: more material wins, equal is a draw', () {
    final s = rules.apply(rules.init(const {}, 1), const SachyAction.timeout());
    expect(rules.result(s)!.toJson()['winner'], 'draw');
    final up = rules.apply(at({0: 'k', 30: 'R', 60: 'K'}), const SachyAction.timeout());
    expect(up.winner, Seat.a);
    expect(rules.result(up)!.stars, 2);
  });

  test('AI against AI: legal moves, a strong AI beats a weak one', () {
    for (final junior in [true, false]) {
      for (var seed = 1; seed <= 2; seed++) {
        var s = rules.init({'junior': junior}, seed);
        final ai = {for (final seat in Seat.values) seat: seatAiPrng(seed, seat)};
        while (!s.over && s.plies < 200) {
          final seat = rules.toMove(s)!;
          final a = rules.aiAction(s, seat, seat == Seat.a ? 5 : 1, ai[seat]!);
          expect(rules.legalActions(s, seat), contains(a));
          s = rules.apply(s, a);
        }
        expect(s.winner, Seat.a, reason: 'junior $junior seed $seed');
      }
    }
  });

  test('the AI takes a free queen and mates in one', () {
    final free = at({60: 'K', 0: 'k', 36: 'N', 19: 'q'});
    expect(rules.aiAction(free, Seat.a, 5, Prng(1)), const SachyAction(Seat.a, 36, 19));
    final mateInOne = at({60: 'K', 4: 'k', 56: 'R', 15: 'R'}); // Ra1-a8 mates
    expect(rules.aiAction(mateInOne, Seat.a, 5, Prng(1)), const SachyAction(Seat.a, 56, 0));
  });

  test('rules files import neither Flutter nor dart:ui', () {
    for (final f in ['rules.dart', 'board.dart', 'ai.dart']) {
      final src = File('lib/src/$f').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse, reason: f);
      expect(src.contains('dart:ui'), isFalse, reason: f);
    }
  });
}
