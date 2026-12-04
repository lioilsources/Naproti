import 'dart:math' as math;
import 'dart:ui';

import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Where things lie on the flat table (specs/games/zebriky.md "Naproti"), in physical table coordinates of a
/// [side]² box: a spiral path of 50 fields from the left edge into the centre, and per physical seat a nest
/// (the seat's left) and a die (the seat's right) in the corners at its edge. The path never turns.
class ZebrikyBoard {
  ZebrikyBoard(this.side, {double turns = 3}) : fields = _spiral(side, turns) {
    var gap = double.infinity;
    for (var i = 2; i <= zebrikyFinish; i++) {
      gap = math.min(gap, (fields[i] - fields[i - 1]).distance);
    }
    final ring = (side * (_rOut - _rIn)) / turns;
    fieldR = math.min(gap, ring) * 0.44;
  }

  static const _rOut = 0.42, _rIn = 0.06, _corner = 0.1;

  final double side;

  /// Field centres; index 0 is unused (each seat has its own nest), 1..50 the path.
  final List<Offset> fields;
  late final double fieldR;

  Offset get center => Offset(side / 2, side / 2);

  /// Nest of physical seat [p]: its left corner (A bottom-left, B top-right).
  Offset nest(Seat p) =>
      p == Seat.a ? Offset(side * _corner, side * (1 - _corner)) : Offset(side * (1 - _corner), side * _corner);

  /// Die of physical seat [p]: its right corner (A bottom-right, B top-left).
  Offset die(Seat p) =>
      p == Seat.a ? Offset(side * (1 - _corner), side * (1 - _corner)) : Offset(side * _corner, side * _corner);

  double get dieSide => side * 0.11;

  /// Field [pos] of a figure whose nest belongs to physical seat [p].
  Offset at(int pos, Seat p) => pos <= 0 ? nest(p) : fields[pos.clamp(1, zebrikyFinish)];

  /// The fields a figure passes on its walk: each field after [from] up to [landed], through the finish and back
  /// when it bounced (spec "Průběh" 2).
  static List<int> walkFields(int from, int landed, {required bool bounced}) {
    if (!bounced) return [for (var i = from + 1; i <= landed; i++) i];
    return [for (var i = from + 1; i <= zebrikyFinish; i++) i, for (var i = zebrikyFinish - 1; i >= landed; i--) i];
  }

  /// Points along a snake from its head [from] to its tail [to]: a wave across the straight line.
  List<Offset> snake(int from, int to, {int n = 24}) {
    final a = fields[from], b = fields[to];
    final d = b - a;
    final len = d.distance;
    if (len == 0) return [a, b];
    final normal = Offset(-d.dy / len, d.dx / len);
    final amp = fieldR * 0.9;
    final waves = math.max(1, (len / (fieldR * 5)).round());
    return [
      for (var i = 0; i <= n; i++)
        a + d * (i / n) + normal * (amp * math.sin(math.pi * waves * i / n) * math.sin(math.pi * i / n)),
    ];
  }

  /// Archimedean spiral from the left edge (radius `_rOut`) clockwise into the centre, fields at equal arc length.
  static List<Offset> _spiral(double side, double turns) {
    const samples = 2400;
    final total = 2 * math.pi * turns;
    final c = Offset(side / 2, side / 2);
    Offset p(double th) {
      final r = side * (_rOut - (_rOut - _rIn) * th / total);
      return c + Offset(math.cos(math.pi + th), math.sin(math.pi + th)) * r;
    }

    final pts = [for (var i = 0; i <= samples; i++) p(total * i / samples)];
    final acc = [0.0];
    for (var i = 1; i < pts.length; i++) {
      acc.add(acc.last + (pts[i] - pts[i - 1]).distance);
    }
    final out = [Offset.zero];
    var k = 0;
    for (var f = 0; f < zebrikyFinish; f++) {
      final s = acc.last * f / (zebrikyFinish - 1);
      while (k < acc.length - 2 && acc[k + 1] < s) {
        k++;
      }
      final span = acc[k + 1] - acc[k];
      out.add(Offset.lerp(pts[k], pts[k + 1], span == 0 ? 0 : ((s - acc[k]) / span).clamp(0.0, 1.0))!);
    }
    return out;
  }
}
