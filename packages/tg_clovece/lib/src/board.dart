import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// The cross on the tilted table: an 11 × 11 grid (seat A coordinates) plus each seat's die in its right corner.
class CloveceView {
  CloveceView(double side, {required bool flip, required TableProjection projection})
    : grid = GridBoardView(side, cloveceSide, flip: flip, projection: projection);

  final GridBoardView grid;

  double get cell => grid.cell;

  /// Centre of [seat]'s die in rules coordinates: the empty corner at the seat's right hand.
  Offset dieAt(Seat seat) => seat == Seat.a ? Offset(9 * cell, 9 * cell) : Offset(2 * cell, 2 * cell);

  /// True when [local] (table widget coordinates) is on [seat]'s die corner.
  bool hitsDie(Seat seat, Offset local) => (grid.rules(local) - dieAt(seat)).distance < cell * 1.8;
}

/// Draws the cross: stand, near edge, track, homes, goals and the dice trays (L0 from tokens).
class CloveceBoardPainter extends CustomPainter {
  CloveceBoardPainter({
    required this.view,
    required this.thickness,
    required this.figures,
    this.highlights = const {},
    this.selected = const [],
    this.lastMove = const [],
  });

  final CloveceView view;
  final double thickness;

  /// Figures per seat (2 or 4): only their homes and goals are drawn in full colour.
  final int figures;
  final Set<int> highlights;
  final List<int> selected, lastMove;

  @override
  void paint(Canvas canvas, Size size) {
    final g = view.grid;
    final s = g.side;
    final pr = g.projection;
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
    if (g.flip) {
      canvas.translate(s, s);
      canvas.rotate(math.pi);
    }
    final c = g.cell;
    canvas.drawRect(
      Rect.fromLTWH(-c * 0.15, -c * 0.15, s + c * 0.3, s + c * 0.3),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardDark));
    for (final seat in Seat.values) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: view.dieAt(seat), width: c * 3.2, height: c * 3.2),
          Radius.circular(c * 0.6),
        ),
        Paint()..color = const Color(Tokens.colorDiceTray),
      );
    }
    final line = Paint()
      ..color = const Color(Tokens.colorBoardEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.12;
    final cells = trackCells;
    for (var i = 0; i < cells.length; i++) {
      canvas.drawLine(g.center(cells[i]), g.center(cells[(i + 1) % cells.length]), line);
    }
    void spot(int cell, int fill, int ring) {
      canvas.drawCircle(g.center(cell), c * 0.4, Paint()..color = Color(fill));
      canvas.drawCircle(
        g.center(cell),
        c * 0.4,
        Paint()
          ..color = Color(ring)
          ..style = PaintingStyle.stroke
          ..strokeWidth = c * 0.07,
      );
    }

    for (final cell in cells) {
      spot(cell, Tokens.colorBoardLight, Tokens.colorBoardEdge);
    }
    for (final seat in Seat.values) {
      final fill = seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
      final ring = seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark;
      spot(cellOf(seat, 0, 0), fill, ring);
      for (var k = trackLen; k <= lastProgress; k++) {
        spot(cellOf(seat, 0, k), fill, ring);
      }
      for (var i = 0; i < figures; i++) {
        spot(cellOf(seat, i, -1), fill, ring);
      }
    }
    for (final q in lastMove) {
      canvas.drawCircle(g.center(q), c * 0.4, Paint()..color = const Color(Tokens.colorBoardLastMove));
    }
    final sel = Paint()
      ..color = const Color(Tokens.colorBoardSelected)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.1;
    for (final q in selected) {
      canvas.drawCircle(g.center(q), c * 0.46, sel);
    }
    for (final q in highlights) {
      canvas.drawCircle(g.center(q), c * 0.2, Paint()..color = const Color(Tokens.colorBoardHighlight));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CloveceBoardPainter old) => true;
}
