import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// Grid position (column, row) of each of the 24 points on the 7×7 lattice, row 0 = seat B's side.
/// The layout is symmetric: point p and 23 − p sit opposite each other through the centre.
const List<(int, int)> pointGrid = [
  (0, 0), (3, 0), (6, 0), (1, 1), (3, 1), (5, 1), (2, 2), (3, 2), (4, 2), //
  (0, 3), (1, 3), (2, 3), (4, 3), (5, 3), (6, 3), //
  (2, 4), (3, 4), (4, 4), (1, 5), (3, 5), (5, 5), (0, 6), (3, 6), (6, 6),
];

/// Geometry of the board in rules coordinates (seat A at the bottom) inside a [side]² box, and the
/// view mapping: [flip] turns rules seat A to the top, [projection] tilts the table (specs/table.md 4.2, 4.8).
class MlynView {
  MlynView(this.side, {required this.flip, required this.projection});

  final double side;
  final bool flip;
  final TableProjection projection;

  /// Distance between neighbouring lattice lines.
  double get cell => side / 7;

  Offset center(int point) => Offset((pointGrid[point].$1 + 0.5) * cell, (pointGrid[point].$2 + 0.5) * cell);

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
    for (var i = 0; i < 24; i++) {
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
}

/// Draws the tilted board: stand, near edge, the three squares with their joints, points and marks.
class BoardPainter extends CustomPainter {
  BoardPainter({
    required this.view,
    required this.deg,
    required this.thickness,
    required this.highlights,
    required this.takeable,
    required this.selected,
    required this.lastMove,
    super.repaint,
  });

  final MlynView view;
  final double deg, thickness;

  /// Points the next tap may go to (empty points get a dot).
  final Set<int> highlights;

  /// Stones of the other seat that may be taken after a mill (ringed).
  final Set<int> takeable;
  final List<int> selected, lastMove;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    final pr = view.projection;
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
      ..strokeWidth = c * 0.08
      ..strokeCap = StrokeCap.round;
    for (final m in mills) {
      canvas.drawLine(view.center(m[0]), view.center(m[2]), line);
    }
    final dot = Paint()..color = const Color(Tokens.colorBoardDark);
    for (var i = 0; i < 24; i++) {
      canvas.drawCircle(view.center(i), c * 0.14, dot);
    }
    final last = Paint()..color = const Color(Tokens.colorBoardLastMove);
    for (final q in lastMove) {
      canvas.drawCircle(view.center(q), c * 0.42, last);
    }
    final sel = Paint()
      ..color = const Color(Tokens.colorBoardSelected)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.09;
    for (final q in selected) {
      canvas.drawCircle(view.center(q), c * 0.4, sel);
    }
    final take = Paint()
      ..color = const Color(Tokens.colorBoardTakeable)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.09;
    for (final q in takeable) {
      canvas.drawCircle(view.center(q), c * 0.44, take);
    }
    final hl = Paint()..color = const Color(Tokens.colorBoardHighlight);
    for (final q in highlights) {
      canvas.drawCircle(view.center(q), c * 0.22, hl);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}

/// Draws the stones as standing figures on the projected points (they are never projected flat).
class PiecesPainter extends CustomPainter {
  PiecesPainter({required this.figures, required this.painter, required this.timeS, required this.heightDp});

  final List<FigureInstance> figures;
  final FigurePainter painter;
  final double timeS, heightDp;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, figures, timeS: timeS, heightDp: heightDp);

  @override
  bool shouldRepaint(PiecesPainter old) => true;
}

/// Stones a seat still has to place, drawn as a small heap in its apron (at that player's own edge).
class HandStones extends StatelessWidget {
  const HandStones({super.key, required this.count, required this.seat, required this.size});

  final int count;
  final Seat seat;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: size,
    child: CustomPaint(painter: _HandPainter(count, seat)),
  );
}

class _HandPainter extends CustomPainter {
  _HandPainter(this.count, this.seat);

  final int count;
  final Seat seat;

  @override
  void paint(Canvas canvas, Size size) {
    if (count <= 0) return;
    const perRow = 5;
    final rows = (count + perRow - 1) ~/ perRow;
    final r = math.min(size.width / (perRow * 2.2), size.height / (rows * 2.2));
    final fill = Paint()..color = Color(seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB);
    final rim = Paint()
      ..color = Color(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.25;
    for (var i = 0; i < count; i++) {
      final row = i ~/ perRow, col = i % perRow;
      final c = Offset(r * 1.1 + col * r * 2.2, size.height / 2 + (row - (rows - 1) / 2) * r * 2.2);
      canvas.drawCircle(c, r, fill);
      canvas.drawCircle(c, r, rim);
    }
  }

  @override
  bool shouldRepaint(_HandPainter old) => old.count != count || old.seat != seat;
}
