import 'package:table_api/table_api.dart';

import 'board.dart';

/// AI of Vrhcáby (specs/games/vrhcaby.md "AI"): whole-turn end positions, 1-ply evaluation, opponent replies
/// over all 21 rolls for the best candidates within a budget of evaluations. Pure Dart, integers only.

/// Pips from the nearest checker of the other seat (also from the bar) that can reach [s]'s blot on [i]; 0 = none.
int shotDistance(Pos p, Seat s, int i) {
  final o = s.other;
  var best = 0;
  void take(int d) {
    if (d > 0 && (best == 0 || d < best)) best = d;
  }

  if (p.bar(o) > 0) take(o == Seat.a ? 24 - i : i + 1);
  for (var j = 0; j < 24; j++) {
    if (p.at(j, o) == 0) continue;
    take(o == Seat.a ? j - i : i - j);
  }
  return best;
}

/// Blots of [s]: all that can be hit at all, and those within 6 pips.
({int all, int near}) exposedBlots(Pos p, Seat s) {
  var all = 0, near = 0;
  for (var i = 0; i < 24; i++) {
    if (p.at(i, s) != 1) continue;
    final d = shotDistance(p, s, i);
    if (d == 0) continue;
    all++;
    if (d <= 6) near++;
  }
  return (all: all, near: near);
}

/// Evaluation of [p] for [me].
int evaluate(Pos p, Seat me) {
  final o = me.other;
  if (p.left(me) == 0) return 100000;
  if (p.left(o) == 0) return -100000;
  var v = 4 * (p.pips(o) - p.pips(me)) + 15 * (p.bar(o) - p.bar(me));
  for (var i = 0; i < 24; i++) {
    final n = p.at(i, me);
    if (n >= 2) {
      v += Pos.inHome(i, me) ? 10 : 5;
    } else if (n == 1) {
      final d = shotDistance(p, me, i);
      v -= d == 0 ? 0 : (d <= 6 ? 12 : (d <= 12 ? 6 : 2));
    }
  }
  return v;
}

/// The 21 distinct rolls with their weight out of 36.
final List<(int, int, int)> allRolls = [
  for (var a = 1; a <= 6; a++)
    for (var b = a; b <= 6; b++) (a, b, a == b ? 1 : 2),
];

class VrhcabyAi {
  VrhcabyAi(this.gen, this.budget);

  final MoveGen gen;
  final int budget;
  int nodes = 0;

  int _eval(Pos p, Seat me) {
    nodes++;
    return evaluate(p, me);
  }

  /// The first step of the path to the best end position; [replies] best candidates are checked against
  /// the opponent's answers.
  Step bestFirstStep(Pos p, Seat seat, List<int> dice, int replies) {
    final finals = gen.finals(p, seat, dice).values.toList();
    final scored = [for (final (st, q) in finals) (st, q, _eval(q, seat))];
    final order = List.of(scored)..sort((x, y) => y.$3 - x.$3); // stable: earlier wins ties
    var best = order.first.$1;
    if (replies <= 0 || order.first.$3 >= 100000) return best;
    int? bestV;
    for (final (st, q, _) in order.take(replies)) {
      final v = _replyValue(q, seat.other);
      if (v == null) break;
      if (bestV == null || v > bestV) {
        bestV = v;
        best = st;
      }
    }
    return best;
  }

  /// −Σ weight × the opponent's best answer over all rolls; null when the budget ran out.
  int? _replyValue(Pos q, Seat opp) {
    var sum = 0;
    for (final (a, b, w) in allRolls) {
      final dice = a == b ? [a, a, a, a] : [a, b];
      final answers = gen.finals(q, opp, dice).values;
      var best = answers.isEmpty ? _eval(q, opp) : null;
      for (final (_, r) in answers) {
        final v = _eval(r, opp);
        if (best == null || v > best) best = v;
      }
      if (nodes > budget) return null;
      sum += w * best!;
    }
    return -sum;
  }
}
