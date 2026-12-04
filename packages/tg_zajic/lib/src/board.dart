import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// Side of the lattice the 11 points sit on (5 × 5 over the whole table).
const zajicLattice = 5;

/// Geometry of the board in rules coordinates (seat A at the bottom) inside a [side]² box, and the
/// view mapping: [flip] turns rules seat A to the top, [projection] tilts the table (specs/table.md 4.2, 4.8).
class ZajicView {
  ZajicView(this.side, {required this.flip, required this.projection});

  final double side;
  final bool flip;
  final TableProjection projection;

  /// Distance between neighbouring lattice lines.
  double get cell => side / zajicLattice;

  Offset center(int point) => Offset((zajicGrid[point].$1 + 0.5) * cell, (zajicGrid[point].$2 + 0.5) * cell);

  /// Rules point → physical flat point.
  Offset physical(Offset rules) => flip ? Offset(side - rules.dx, side - rules.dy) : rules;

  Offset screen(Offset rules) => projection.toScreen(physical(rules));

  /// Table-local screen point → rules point.
  Offset rules(Offset local) => physical(projection.toBoard(local));

  /// The nearest point within half a cell, or the nearest of [targets] within [snapCells] cells (4.1), or -1.
  int pointAt(Offset local, {Iterable<int> targets = const [], double snapCells = 0}) {
    final p = rules(local);
    var hit = -1;
    var hitD = cell * 0.5;
    for (var i = 0; i < zajicPoints; i++) {
      final d = (center(i) - p).distance;
      if (d <= hitD) {
        hit = i;
        hitD = d;
      }
    }
    if (hit >= 0 && (targets.isEmpty || targets.contains(hit))) return hit;
    var best = -1;
    var bestD = math.max(snapCells, 0.5) * cell;
    for (final t in targets) {
      final d = (center(t) - p).distance;
      if (d <= bestD) {
        best = t;
        bestD = d;
      }
    }
    return best >= 0 ? best : hit;
  }

  /// A figure standing at [rules]: feet on screen and depth scale.
  ({Offset feet, double scale}) stand(Offset rules) {
    final scale = projection.depthScale(physical(rules));
    return (feet: screen(rules) + Offset(0, cell * 0.22 * scale), scale: scale);
  }
}

/// Draws the tilted board: stand, near edge, the lines and points, marks, and the stall pips on both long edges.
class ZajicBoardPainter extends CustomPainter {
  ZajicBoardPainter({
    required this.view,
    required this.thickness,
    required this.highlights,
    required this.selected,
    required this.lastMove,
    required this.stall,
    required this.stallLimit,
  });

  final ZajicView view;
  final double thickness;

  /// Points the next tap may go to.
  final Set<int> highlights;
  final List<int> selected, lastMove;
  final int stall, stallLimit;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    final pr = view.projection;
    final deg = pr.deg;
    final tilt = (deg.abs() / 16).clamp(0.0, 1.6);
    if (tilt > 0) {
      final nearY = deg > 0 ? s : 0.0;
      final a = pr.toScreen(Offset(0, nearY)), b = pr.toScreen(Offset(s, nearY));
      final dir = deg > 0 ? 1.0 : -1.0;
      final h = thickness * s * tilt * dir;
      final stand = Rect.fromCenter(
        center: pr.toScreen(Offset(s / 2, s / 2)) + Offset(0, dir * s * 0.08),
        width: s * 0.3,
        height: s * 0.5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(stand, Radius.circular(s * 0.03)),
        Paint()..color = const Color(Tokens.colorBoardStand),
      );
      canvas.drawPath(
        Path()..addPolygon([a, b, b + Offset(0, h), a + Offset(0, h)], true),
        Paint()..color = const Color(Tokens.colorBoardEdgeShade),
      );
    }
    canvas.save();
    canvas.transform(pr.matrix);
    if (view.flip) {
      canvas.translate(s, s);
      canvas.rotate(math.pi);
    }
    final c = view.cell;
    canvas.drawRect(
      Rect.fromLTWH(-c * 0.1, -c * 0.1, s + c * 0.2, s + c * 0.2),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardLight));
    final line = Paint()
      ..color = const Color(Tokens.colorBoardDark)
      ..strokeWidth = c * 0.07
      ..strokeCap = StrokeCap.round;
    for (var p = 0; p < zajicPoints; p++) {
      for (final q in zajicAdjacency[p]) {
        if (q > p) canvas.drawLine(view.center(p), view.center(q), line);
      }
    }
    final dot = Paint()..color = const Color(Tokens.colorBoardDark);
    for (var i = 0; i < zajicPoints; i++) {
      canvas.drawCircle(view.center(i), c * 0.16, dot);
    }
    final last = Paint()..color = const Color(Tokens.colorBoardLastMove);
    for (final q in lastMove) {
      canvas.drawCircle(view.center(q), c * 0.36, last);
    }
    final sel = Paint()
      ..color = const Color(Tokens.colorBoardSelected)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.08;
    for (final q in selected) {
      canvas.drawCircle(view.center(q), c * 0.38, sel);
    }
    final hl = Paint()..color = const Color(Tokens.colorBoardHighlight);
    for (final q in highlights) {
      canvas.drawCircle(view.center(q), c * 0.2, hl);
    }
    _pips(canvas, c);
    canvas.restore();
  }

  /// The stall counter twice, on the left and right edge, turned by 180° (spec "Naproti").
  void _pips(Canvas canvas, double c) {
    if (stallLimit <= 0) return;
    final s = view.side;
    final empty = Paint()
      ..color = const Color(Tokens.colorBoardDark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.03;
    final full = Paint()..color = const Color(Tokens.colorBoardSelected);
    final step = s * 0.8 / stallLimit;
    for (var i = 0; i < stallLimit; i++) {
      final y = s * 0.9 - (i + 0.5) * step;
      for (final at in [Offset(c * 0.25, y), Offset(s - c * 0.25, s - y)]) {
        canvas.drawCircle(at, c * 0.09, i < stall ? full : empty);
      }
    }
  }

  @override
  bool shouldRepaint(ZajicBoardPainter old) => true;
}
