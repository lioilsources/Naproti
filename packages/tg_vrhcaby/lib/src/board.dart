import 'package:table_api/table_api.dart';

/// Board positions and single checker steps of Vrhcáby (specs/games/vrhcaby.md "Průběh"). Pure Dart.

/// `from` of a step that enters from the bar.
const vrhcabyBar = 24;

/// `to` of a step that bears a checker off.
const vrhcabyOff = 25;

/// One checker moved by one die.
typedef Step = ({int from, int to, int die});

/// A position: 24 points in seat A coordinates (+A, −B), bars and borne-off checkers.
class Pos {
  Pos(this.points, this.barA, this.barB, this.offA, this.offB);

  /// The standard start (15 checkers) or the junior one (8), seat B mirrored (`index → 23 − index`).
  factory Pos.start({required bool junior}) {
    final a = junior ? const {23: 2, 12: 3, 5: 3} : const {23: 2, 12: 5, 7: 3, 5: 5};
    final p = List.filled(24, 0);
    a.forEach((i, n) {
      p[i] = n;
      p[23 - i] = -n;
    });
    return Pos(p, 0, 0, 0, 0);
  }

  final List<int> points;
  int barA, barB, offA, offB;

  Pos copy() => Pos(List.of(points), barA, barB, offA, offB);

  int bar(Seat s) => s == Seat.a ? barA : barB;
  int off(Seat s) => s == Seat.a ? offA : offB;

  /// Checkers of [s] on point [i].
  int at(int i, Seat s) {
    final v = points[i];
    return s == Seat.a ? (v > 0 ? v : 0) : (v < 0 ? -v : 0);
  }

  /// Checkers of [s] on the board and the bar.
  int left(Seat s) {
    var n = bar(s);
    for (var i = 0; i < 24; i++) {
      n += at(i, s);
    }
    return n;
  }

  /// Pip count of [s]: A index + 1, B 24 − index, bar 25.
  int pips(Seat s) {
    var n = bar(s) * 25;
    for (var i = 0; i < 24; i++) {
      n += at(i, s) * (s == Seat.a ? i + 1 : 24 - i);
    }
    return n;
  }

  static bool inHome(int i, Seat s) => s == Seat.a ? i <= 5 : i >= 18;

  bool allHome(Seat s) {
    if (bar(s) > 0) return false;
    for (var i = 0; i < 24; i++) {
      if (at(i, s) > 0 && !inHome(i, s)) return false;
    }
    return true;
  }

  String get key => '${points.join(',')}|$barA|$barB|$offA|$offB';

  /// Single steps of [s] with die [d], ordered by `from`.
  List<Step> steps(Seat s, int d) {
    final out = <Step>[];
    final dir = s == Seat.a ? -1 : 1;
    if (bar(s) > 0) {
      final t = s == Seat.a ? 24 - d : d - 1;
      if (at(t, s.other) < 2) out.add((from: vrhcabyBar, to: t, die: d));
      return out;
    }
    final home = allHome(s);
    for (var i = 0; i < 24; i++) {
      if (at(i, s) == 0) continue;
      final t = i + dir * d;
      if (t >= 0 && t <= 23) {
        if (at(t, s.other) < 2) out.add((from: i, to: t, die: d));
      } else if (home && (t == -1 || t == 24 || !_behind(i, s))) {
        out.add((from: i, to: vrhcabyOff, die: d));
      }
    }
    return out;
  }

  /// True when [s] has a checker farther from home than [i] (A: higher index, B: lower).
  bool _behind(int i, Seat s) {
    for (var j = 0; j < 24; j++) {
      if (at(j, s) > 0 && (s == Seat.a ? j > i : j < i)) return true;
    }
    return false;
  }

  /// The position after [st] by [s]; whether it hit a blot.
  (Pos, bool) play(Step st, Seat s) {
    final p = copy();
    final sign = s == Seat.a ? 1 : -1;
    if (st.from == vrhcabyBar) {
      s == Seat.a ? p.barA-- : p.barB--;
    } else {
      p.points[st.from] -= sign;
    }
    if (st.to == vrhcabyOff) {
      s == Seat.a ? p.offA++ : p.offB++;
      return (p, false);
    }
    final hit = p.at(st.to, s.other) == 1;
    if (hit) {
      p.points[st.to] = 0;
      s == Seat.a ? p.barB++ : p.barA++;
    }
    p.points[st.to] += sign;
    return (p, hit);
  }
}

/// [dice] without one [d].
List<int> withoutDie(List<int> dice, int d) {
  final out = List.of(dice);
  out.remove(d);
  return out;
}

/// Legal moves: the larger-die and use-both rules over every order of the dice ("Povinnost").
class MoveGen {
  final Map<String, int> _maxUse = {};

  /// Most dice of [dice] that [s] can use from [p].
  int maxUse(Pos p, Seat s, List<int> dice) {
    if (dice.isEmpty) return 0;
    final key = '${p.key}#${dice.join(',')}';
    final known = _maxUse[key];
    if (known != null) return known;
    var best = 0;
    for (final d in dice.toSet()) {
      for (final st in p.steps(s, d)) {
        final n = 1 + maxUse(p.play(st, s).$1, s, withoutDie(dice, d));
        if (n > best) best = n;
        if (best == dice.length) break;
      }
      if (best == dice.length) break;
    }
    return _maxUse[key] = best;
  }

  /// Steps [s] may play now, ordered by `from`, then `die`.
  List<Step> legal(Pos p, Seat s, List<int> dice) {
    if (dice.isEmpty) return const [];
    final values = dice.toSet().toList()..sort();
    final cand = <(Step, int)>[];
    for (final d in values) {
      for (final st in p.steps(s, d)) {
        cand.add((st, 1 + maxUse(p.play(st, s).$1, s, withoutDie(dice, d))));
      }
    }
    var m = 0;
    for (final (_, n) in cand) {
      if (n > m) m = n;
    }
    if (m == 0) return const [];
    var keep = [
      for (final (st, n) in cand)
        if (n == m) st,
    ];
    if (m == 1 && values.length == 2) {
      final larger = keep.where((st) => st.die == values.last).toList();
      if (larger.isNotEmpty) keep = larger;
    }
    keep.sort((x, y) => x.from != y.from ? x.from - y.from : x.die - y.die);
    return keep;
  }

  /// Every end position of the turn (all legal step paths), each with the first step of the first path to it.
  Map<String, (Step, Pos)> finals(Pos p, Seat s, List<int> dice) {
    final out = <String, (Step, Pos)>{};
    final seen = <String>{};
    void walk(Pos q, List<int> left, Step? first) {
      if (!seen.add('${q.key}#${left.join(',')}')) return;
      final ls = legal(q, s, left);
      if (ls.isEmpty || q.left(s) == 0) {
        if (first != null) out.putIfAbsent(q.key, () => (first, q));
        return;
      }
      for (final st in ls) {
        walk(q.play(st, s).$1, withoutDie(left, st.die), first ?? st);
      }
    }

    walk(p, dice, null);
    return out;
  }
}
