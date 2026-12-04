import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

/// Draws the Piškvorky board in the tilted table plane (L0 from tokens): stand and near edge, squared paper,
/// stones as point-symmetric team tokens (seat A a disc with a cross, B a disc with a ring), the last stone,
/// the picked cell with a ghost stone, the hint and the winning line.
class PiskvorkyBoardPainter extends CustomPainter {
  PiskvorkyBoardPainter({
    required this.view,
    required this.thickness,
    required this.board,
    this.picked = -1,
    this.pickedTeam = 0,
    this.hint = -1,
    this.lastMove = -1,
    this.lastPop = 1,
    this.winLine = const [],
  });

  final GridBoardView view;
  final double thickness;

  /// v3 board: `a`, `b`, `.` (rules seats; [view] handles the flip).
  final String board;
  final int picked, pickedTeam, hint, lastMove;

  /// 0→1 while the last stone drops onto the board.
  final double lastPop;
  final List<int> winLine;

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
    final rim = math.min(c * 0.15, s * 0.02);
    canvas.drawRect(
      Rect.fromLTWH(-rim, -rim, s + 2 * rim, s + 2 * rim),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardLight));
    Rect cellRect(int q, [double k = 1]) => Rect.fromCenter(center: view.center(q), width: c * k, height: c * k);
    if (lastMove >= 0) canvas.drawRect(cellRect(lastMove), Paint()..color = const Color(Tokens.colorBoardLastMove));
    for (final q in winLine) {
      canvas.drawRect(cellRect(q), Paint()..color = const Color(Tokens.colorBoardHighlight));
    }
    final grid = Paint()
      ..color = const Color(Tokens.colorBoardEdge)
      ..strokeWidth = math.max(1, c * 0.04);
    for (var i = 1; i < view.n; i++) {
      canvas.drawLine(Offset(i * c, 0), Offset(i * c, s), grid);
      canvas.drawLine(Offset(0, i * c), Offset(s, i * c), grid);
    }
    for (var q = 0; q < board.length; q++) {
      final ch = board[q];
      if (ch == '.') continue;
      _stone(canvas, view.center(q), c * 0.4 * (q == lastMove ? _popScale(lastPop) : 1), ch == 'a' ? 0 : 1, 1);
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = c * 0.1
      ..color = const Color(Tokens.colorBoardSelected);
    if (picked >= 0) {
      _stone(canvas, view.center(picked), c * 0.4, pickedTeam, 0.45);
      canvas.drawRect(cellRect(picked, 0.86), ring);
    }
    if (hint >= 0) canvas.drawRect(cellRect(hint, 0.86), ring);
    if (winLine.length >= 2) {
      canvas.drawLine(
        view.center(winLine.first),
        view.center(winLine.last),
        Paint()
          ..color = const Color(Tokens.colorUiAccent)
          ..strokeWidth = c * 0.12
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  static double _popScale(double t) => t >= 1 ? 1 : 0.6 + 0.55 * math.sin(t * math.pi * 0.75);

  /// A team token of radius [r]: point-symmetric, so it reads the same from both edges.
  static void _stone(Canvas canvas, Offset at, double r, int team, double alpha) {
    final fill = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB).withValues(alpha: alpha);
    final dark = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark).withValues(alpha: alpha);
    canvas.drawCircle(at + Offset(0, r * 0.12), r, Paint()..color = const Color(Tokens.colorFigureShadow));
    canvas.drawCircle(at, r, Paint()..color = fill);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.16
      ..strokeCap = StrokeCap.round
      ..color = dark;
    canvas.drawCircle(at, r * 0.92, ink);
    if (team == 0) {
      final d = r * 0.4;
      canvas.drawLine(at + Offset(-d, -d), at + Offset(d, d), ink);
      canvas.drawLine(at + Offset(d, -d), at + Offset(-d, d), ink);
    } else {
      canvas.drawCircle(at, r * 0.42, ink);
    }
  }

  @override
  bool shouldRepaint(PiskvorkyBoardPainter old) => true;
}
