import 'dart:math' as math;
import 'package:flutter/rendering.dart';

import 'package:shared_gen/shared_gen.dart';

import 'geometry.dart';

/// A square grid board of [n] × [n] cells in a [side]² box, in rules coordinates (seat A at the bottom, cell 0
/// top-left), with the physical [flip] (the drawn top player starts, 4.7) and the seesaw [projection] (4.8).
/// A narrower board of [cols] < [n] columns (n rows) sits centred in the same box.
class GridBoardView {
  GridBoardView(this.side, this.n, {required this.flip, required this.projection, int? cols}) : cols = cols ?? n;

  final double side;
  final int n;

  /// Columns per row; [n] for a square board.
  final int cols;
  final bool flip;
  final TableProjection projection;

  double get cell => side / n;
  int row(int sq) => sq ~/ cols;
  int col(int sq) => sq % cols;

  /// Left edge of the board in the box (0 when square).
  double get x0 => (n - cols) * cell / 2;

  Offset center(int sq) => Offset(x0 + (col(sq) + 0.5) * cell, (row(sq) + 0.5) * cell);

  /// Rules point → physical flat point.
  Offset physical(Offset rules) => flip ? Offset(side - rules.dx, side - rules.dy) : rules;

  Offset screen(Offset rules) => projection.toScreen(physical(rules));

  /// Table-local screen point → rules point.
  Offset rules(Offset local) => physical(projection.toBoard(local));

  /// The cell under [local], or the nearest of [targets] within [snapCells] cells (4.1), or −1.
  int cellAt(Offset local, {Iterable<int> targets = const [], double snapCells = 0}) {
    final p = rules(local);
    final r = (p.dy / cell).floor(), c = ((p.dx - x0) / cell).floor();
    final hit = r < 0 || c < 0 || r >= n || c >= cols ? -1 : r * cols + c;
    if (hit >= 0 && (targets.isEmpty || targets.contains(hit))) return hit;
    var best = -1;
    var bestD = snapCells * cell;
    for (final t in targets) {
      final d = (center(t) - p).distance;
      if (d <= bestD) {
        best = t;
        bestD = d;
      }
    }
    return best >= 0 ? best : hit;
  }

  /// A figure standing on [sq]: feet on screen and depth scale.
  ({Offset feet, double scale}) stand(Offset rules) {
    final scale = projection.depthScale(physical(rules));
    return (feet: screen(rules) + Offset(0, cell * 0.32 * scale), scale: scale);
  }
}

/// Draws a tilted checker board: stand, near edge, light and dark cells, highlights (L0 from tokens).
class CheckerBoardPainter extends CustomPainter {
  CheckerBoardPainter({
    required this.view,
    required this.thickness,
    this.highlights = const {},
    this.selected = const [],
    this.lastMove = const [],
    super.repaint,
  });

  final GridBoardView view;
  final double thickness;
  final Set<int> highlights;
  final List<int> selected, lastMove;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    final pr = view.projection;
    final deg = pr.deg;
    final tilt = (deg.abs() / 16).clamp(0.0, 1.6);
    if (tilt > 0) {
      final nearY = deg > 0 ? s : 0.0;
      final a = pr.toScreen(Offset(view.x0, nearY)), b = pr.toScreen(Offset(s - view.x0, nearY));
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
    final x0 = view.x0, bw = view.cols * c;
    canvas.drawRect(
      Rect.fromLTWH(x0 - c * 0.15, -c * 0.15, bw + c * 0.3, s + c * 0.3),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(Rect.fromLTWH(x0, 0, bw, s), Paint()..color = const Color(Tokens.colorBoardLight));
    final dark = Paint()..color = const Color(Tokens.colorBoardDark);
    for (var i = 0; i < view.n * view.cols; i++) {
      if ((view.row(i) + view.col(i)).isOdd) {
        canvas.drawRect(Rect.fromCenter(center: view.center(i), width: c, height: c), dark);
      }
    }
    void mark(Iterable<int> cells, int color, {bool ring = false}) {
      final p = Paint()..color = Color(color);
      if (ring) {
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = c * 0.1;
      }
      for (final q in cells) {
        final k = ring ? 0.86 : 1.0;
        canvas.drawRect(Rect.fromCenter(center: view.center(q), width: c * k, height: c * k), p);
      }
    }

    mark(lastMove, Tokens.colorBoardLastMove);
    mark(selected, Tokens.colorBoardSelected, ring: true);
    for (final q in highlights) {
      canvas.drawCircle(view.center(q), c * 0.2, Paint()..color = const Color(Tokens.colorBoardHighlight));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CheckerBoardPainter old) => true;
}
