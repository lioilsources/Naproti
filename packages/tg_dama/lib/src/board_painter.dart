import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// Geometry of the 8×8 board in rules coordinates (seat A at the bottom) inside a [side]² box,
/// and the view mapping: [flip] turns rules seat A to the top (the drawn seat B started), [projection]
/// tilts the physical table (specs/table.md 4.2, 4.8).
class DamaView {
  DamaView(this.side, {required this.flip, required this.projection});

  final double side;
  final bool flip;
  final TableProjection projection;

  double get cell => side / 8;

  Offset center(int square) => Offset((colOf(square) + 0.5) * cell, (rowOf(square) + 0.5) * cell);

  /// Rules point → physical flat point.
  Offset physical(Offset rules) => flip ? Offset(side - rules.dx, side - rules.dy) : rules;

  Offset screen(Offset rules) => projection.toScreen(physical(rules));

  /// Table-local screen point → rules point.
  Offset rules(Offset local) => physical(projection.toBoard(local));

  /// The square under [local], or the nearest of [targets] within [snapCells] cells (4.1), or -1.
  int squareAt(Offset local, {Iterable<int> targets = const [], double snapCells = 0}) {
    final p = rules(local);
    final r = (p.dy / cell).floor(), c = (p.dx / cell).floor();
    final hit = squareAt8(r, c);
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

  /// Physical seat of a rules seat.
  Seat physicalSeat(Seat rulesSeat) => flip ? rulesSeat.other : rulesSeat;
}

int squareAt8(int r, int c) => squareAt(r, c);

/// Draws the tilted board: stand, visible edge on the near side, squares, highlights.
class BoardPainter extends CustomPainter {
  BoardPainter({
    required this.view,
    required this.deg,
    required this.thickness,
    required this.highlights,
    required this.selected,
    required this.lastMove,
    super.repaint,
  });

  final DamaView view;
  final double deg, thickness;
  final Set<int> highlights;
  final List<int> selected, lastMove;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    final pr = view.projection;
    // Stand under the middle and the board's near side, in the world's material (L0: tokens).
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
      Rect.fromLTWH(-c * 0.15, -c * 0.15, s + c * 0.3, s + c * 0.3),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardLight));
    final dark = Paint()..color = const Color(Tokens.colorBoardDark);
    for (var i = 0; i < 32; i++) {
      canvas.drawRect(Rect.fromCenter(center: view.center(i), width: c, height: c), dark);
    }
    void mark(Iterable<int> squares, int color, {bool ring = false}) {
      final p = Paint()..color = Color(color);
      if (ring) {
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = c * 0.1;
      }
      for (final q in squares) {
        final r = Rect.fromCenter(center: view.center(q), width: c * (ring ? 0.86 : 1), height: c * (ring ? 0.86 : 1));
        canvas.drawRect(r, p);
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
  bool shouldRepaint(BoardPainter old) => true;
}

/// Draws the pieces as standing figures on the projected squares (they are never projected flat).
class PiecesPainter extends CustomPainter {
  PiecesPainter({
    required this.figures,
    required this.painter,
    required this.timeS,
    required this.heightDp,
    super.repaint,
  });

  final List<FigureInstance> figures;
  final FigurePainter painter;
  final double timeS, heightDp;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, figures, timeS: timeS, heightDp: heightDp);

  @override
  bool shouldRepaint(PiecesPainter old) => true;
}
