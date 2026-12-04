import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// The 7 × 6 grid lying across the table (specs/games/ctyri.md "Naproti") in a [side]² box, rules coordinates:
/// rules column c is a horizontal strip (c = 0 at the top), rules row r runs left to right, so the grid's bottom
/// (row 5) is the right edge and discs slide in from the left. [flip] turns it by 180° (the drawn top player
/// starts, 4.7), [projection] tilts the physical table (4.8).
class CtyriView {
  CtyriView(this.side, {required this.flip, required this.projection});

  final double side;
  final bool flip;
  final TableProjection projection;

  double get cell => side / cols;

  /// Left edge of the grid (the open end).
  double get x0 => (side - rows * cell) / 2;

  Offset center(int hole) => Offset(x0 + (hole ~/ cols + 0.5) * cell, (hole % cols + 0.5) * cell);

  /// Where a disc dropped into [col] starts its slide: just outside the open end.
  Offset entry(int col) => Offset(x0 - 0.5 * cell, (col + 0.5) * cell);

  /// Rules point → physical flat point.
  Offset physical(Offset rules) => flip ? Offset(side - rules.dx, side - rules.dy) : rules;

  Offset screen(Offset rules) => projection.toScreen(physical(rules));

  /// Table-local screen point → rules point.
  Offset rules(Offset local) => physical(projection.toBoard(local));

  /// The column whose strip is under [local] (anywhere along it), or −1.
  int colAt(Offset local) {
    final p = rules(local);
    if (p.dx < 0 || p.dx > side) return -1;
    final c = (p.dy / cell).floor();
    return c < 0 || c >= cols ? -1 : c;
  }
}

/// A disc on its way: hole it lands on, its rules seat and where it is now (rules point).
typedef MovingDisc = ({int hole, Seat seat, Offset at});

/// Draws the tilted table with the grid, the discs, the winning line and the hint strip (L0 from tokens).
class CtyriPainter extends CustomPainter {
  CtyriPainter({
    required this.view,
    required this.thickness,
    required this.board,
    this.moving,
    this.lastHole = -1,
    this.line = const [],
    this.hintCol = -1,
    super.repaint,
  });

  final CtyriView view;
  final double thickness;

  /// v2 board: `a`, `b`, `.`.
  final String board;
  final MovingDisc? moving;
  final int lastHole, hintCol;
  final List<int> line;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    final pr = view.projection;
    final deg = pr.deg;
    final tilt = (deg.abs() / 16).clamp(0.0, 1.6);
    if (tilt > 0) {
      // Stand under the middle and the visible side of the near edge (4.8).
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
    final c = view.cell, x0 = view.x0;
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardLight));
    // The grid's frame and its floor (the bottom of the grid, on the right).
    final frame = Rect.fromLTWH(x0 - c * 0.08, c * 0.04, rows * c + c * 0.16, s - c * 0.08);
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, Radius.circular(c * 0.2)),
      Paint()..color = const Color(Tokens.colorBoardDark),
    );
    canvas.drawRect(
      Rect.fromLTWH(x0 + rows * c - c * 0.02, 0, c * 0.22, s),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    if (hintCol >= 0) {
      canvas.drawRect(Rect.fromLTWH(0, hintCol * c, s, c), Paint()..color = const Color(Tokens.colorBoardHighlight));
    }
    final hole = Paint()..color = const Color(Tokens.colorUiBackground);
    for (var i = 0; i < board.length; i++) {
      final ch = board[i];
      if (ch == '.' || (moving != null && moving!.hole == i)) {
        canvas.drawCircle(view.center(i), c * 0.38, hole);
      } else {
        _disc(canvas, view.center(i), ch == 'a' ? Seat.a : Seat.b);
      }
    }
    final m = moving;
    if (m != null) _disc(canvas, m.at, m.seat);
    if (lastHole >= 0 && m == null) {
      canvas.drawCircle(view.center(lastHole), c * 0.1, Paint()..color = const Color(Tokens.colorBoardLastMove));
    }
    final ring = Paint()
      ..color = const Color(Tokens.colorBoardSelected)
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.08;
    for (final q in line) {
      canvas.drawCircle(view.center(q), c * 0.42, ring);
    }
    canvas.restore();
  }

  /// A disc in its team's colour with a darker rim (the world's `pawn` portrait comes with art, 9.2).
  void _disc(Canvas canvas, Offset at, Seat seat) {
    final c = view.cell;
    final a = seat == Seat.a;
    canvas.drawCircle(at, c * 0.4, Paint()..color = Color(a ? Tokens.colorTeamADark : Tokens.colorTeamBDark));
    canvas.drawCircle(at, c * 0.33, Paint()..color = Color(a ? Tokens.colorTeamA : Tokens.colorTeamB));
    canvas.drawCircle(
      at,
      c * 0.2,
      Paint()
        ..color = Color(a ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = c * 0.04,
    );
  }

  @override
  bool shouldRepaint(CtyriPainter old) => true;
}
