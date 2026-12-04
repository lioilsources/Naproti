import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_kit/table_kit.dart';

/// A move being shown: the board before it, the placed cell, the flipped cells and when it started (seconds).
typedef DiscFlip = ({String before, int cell, List<int> flips, double t0});

/// Distance in cells (king steps) between two cells of the 8×8 board.
int cellDistance(int a, int b) => math.max(((a >> 3) - (b >> 3)).abs(), ((a & 7) - (b & 7)).abs());

/// Seconds until the last disc of [anim] lies flat again.
double flipSpan(DiscFlip anim, double flipS, double staggerS) {
  var far = 0;
  for (final f in anim.flips) {
    far = math.max(far, cellDistance(anim.cell, f));
  }
  return flipS + far * staggerS;
}

/// Draws the discs flat on the tilted board (class C tokens, NAPROTI_PLAN 7.2): each side has one team's
/// face. A flip turns the disc over its axis and shows the other face from the half-way point; discs flip
/// one after another outwards from the placed one.
class DiscsPainter extends CustomPainter {
  DiscsPainter({
    required this.view,
    required this.board,
    required this.anim,
    required this.now,
    required this.flipS,
    required this.staggerS,
    required this.facing,
    this.faces = const {},
    super.repaint,
  });

  final GridBoardView view;

  /// v2 board: `a`, `b` or `.` per cell.
  final String board;
  final DiscFlip? anim;
  final double now, flipS, staggerS;

  /// Rotation of each team's face on the flat table (0 faces seat A's edge, π seat B's).
  final double Function(int team) facing;

  /// Each team's face from the world pack (its pawn's portrait); a team without one gets the face drawn by code.
  final Map<int, ui.Image> faces;

  static int? teamOf(String ch) => switch (ch) {
    'a' => 0,
    'b' => 1,
    _ => null,
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(view.projection.matrix);
    final a = anim;
    for (var i = 0; i < 64; i++) {
      final team = teamOf(board[i]);
      if (team == null) continue;
      final at = view.physical(view.center(i));
      if (a == null) {
        _disc(canvas, at, team, team, 0, 1);
      } else if (i == a.cell) {
        final u = ((now - a.t0) / flipS).clamp(0.0, 1.0);
        _disc(canvas, at, team, team, 0, 1.35 - 0.35 * u, alpha: u);
      } else if (a.flips.contains(i)) {
        final u = ((now - a.t0 - cellDistance(a.cell, i) * staggerS) / flipS).clamp(0.0, 1.0);
        _disc(canvas, at, teamOf(a.before[i])!, team, u, 1);
      } else {
        _disc(canvas, at, team, team, 0, 1);
      }
    }
    canvas.restore();
  }

  /// One disc at physical [at]: [u] 0–1 of the flip from [from]'s face to [to]'s, [grow] its scale.
  void _disc(Canvas canvas, Offset at, int from, int to, double u, double grow, {double alpha = 1}) {
    final r = view.cell * 0.4 * grow;
    final team = u < 0.5 ? from : to;
    final squash = math.max(0.06, (math.cos(u * math.pi)).abs());
    final lift = r * 0.5 * math.sin(u * math.pi);
    final a = (alpha * 255).round();
    canvas.drawOval(
      Rect.fromCenter(center: at + Offset(r * 0.08, r * 0.12), width: 2 * r * squash, height: 2 * r),
      Paint()..color = const Color(Tokens.colorFigureShadow).withAlpha((0x55 * alpha).round()),
    );
    canvas.save();
    canvas.translate(at.dx, at.dy - lift);
    canvas.rotate(facing(team));
    canvas.scale(squash, 1);
    final dark = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark).withAlpha(a);
    // Rim (the disc's edge), then the face.
    canvas.drawCircle(Offset(0, r * 0.08), r, Paint()..color = dark);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB).withAlpha(a),
    );
    final art = faces[team];
    if (art != null && squash > 0.35) {
      paintRound(canvas, art, Offset.zero, r * 0.84, opacity: alpha);
    } else if (squash > 0.35) {
      final eye = Paint()..color = const Color(Tokens.colorFigureEye).withAlpha(a);
      final pupil = Paint()..color = const Color(Tokens.colorFigurePupil).withAlpha(a);
      for (final x in [-0.32, 0.32]) {
        canvas.drawCircle(Offset(x * r, -0.15 * r), 0.2 * r, eye);
        canvas.drawCircle(Offset(x * r, -0.12 * r), 0.1 * r, pupil);
      }
      canvas.drawArc(
        Rect.fromCenter(center: Offset(0, 0.12 * r), width: 0.7 * r, height: 0.45 * r),
        0.2,
        math.pi - 0.4,
        false,
        Paint()
          ..color = dark
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.1
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DiscsPainter old) => true;
}
