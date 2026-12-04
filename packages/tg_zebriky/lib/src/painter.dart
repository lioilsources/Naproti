import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'path.dart';
import 'rules.dart';

/// One die at a seat's corner as drawn now: the face, a spin, a hop and whether it waits for a tap.
typedef ZebrikyDieLook = ({int face, double angle, double lift, bool ready});

/// The flat table drawn by code (L0, specs/games/zebriky.md "Sloty"): ground, the spiral path without numbers,
/// ladders and snakes of the layout, the two nests, and each seat's die standing upright on its corner.
class ZebrikyTablePainter extends CustomPainter {
  ZebrikyTablePainter({
    required this.board,
    required this.projection,
    required this.thickness,
    required this.jumps,
    required this.nestTeam,
    required this.dieType,
    required this.dice,
    required this.dicePainter,
    this.dieSheet,
  });

  final ZebrikyBoard board;
  final TableProjection projection;
  final double thickness;
  final Map<int, int> jumps;

  /// The team (0 = A, 1 = B) whose figure starts in the nest of each physical seat.
  final Map<Seat, int> nestTeam;
  final DieType dieType;
  final Map<Seat, ZebrikyDieLook> dice;
  final DicePainter dicePainter;
  final SpriteSheet? dieSheet;

  @override
  void paint(Canvas canvas, Size size) {
    final s = board.side;
    final pr = projection;
    final tilt = (pr.deg.abs() / 16).clamp(0.0, 1.6);
    if (tilt > 0) {
      final nearY = pr.deg > 0 ? s : 0.0;
      final a = pr.toScreen(Offset(0, nearY)), b = pr.toScreen(Offset(s, nearY));
      final h = thickness * s * tilt * (pr.deg > 0 ? 1 : -1);
      canvas.drawPath(
        Path()..addPolygon([a, b, b + Offset(0, h), a + Offset(0, h)], true),
        Paint()..color = const Color(Tokens.colorBoardEdgeShade),
      );
    }
    canvas.save();
    canvas.transform(pr.matrix);
    _flat(canvas);
    canvas.restore();
    // Dice stand upright on the projected corner (like figures, 4.8).
    for (final p in Seat.values) {
      final look = dice[p]!;
      final at = board.die(p);
      final k = pr.depthScale(at);
      dicePainter.paint(
        canvas,
        pr.toScreen(at) - Offset(0, look.lift * board.dieSide * 0.5 * k),
        board.dieSide * k,
        dieType,
        look.face,
        angle: look.angle,
        held: look.ready,
        sheet: dieSheet,
      );
    }
  }

  void _flat(Canvas canvas) {
    final s = board.side;
    final r = board.fieldR;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-r * 0.3, -r * 0.3, s + r * 0.6, s + r * 0.6), Radius.circular(r)),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s, s), Radius.circular(r * 0.8)),
      Paint()..color = const Color(Tokens.colorZebrikyGround),
    );
    final f = board.fields;
    final ribbon = Path()..moveTo(f[1].dx, f[1].dy);
    for (var i = 2; i <= zebrikyFinish; i++) {
      ribbon.lineTo(f[i].dx, f[i].dy);
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..color = const Color(Tokens.colorZebrikyFieldEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 1.3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final edge = Paint()
      ..color = const Color(Tokens.colorZebrikyFieldEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.12;
    for (var i = 1; i < zebrikyFinish; i++) {
      canvas.drawCircle(
        f[i],
        r,
        Paint()..color = Color(i.isOdd ? Tokens.colorZebrikyField : Tokens.colorZebrikyFieldAlt),
      );
      canvas.drawCircle(f[i], r, edge);
    }
    final goal = f[zebrikyFinish];
    canvas.drawCircle(goal, r * 1.35, Paint()..color = const Color(Tokens.colorZebrikyFinish));
    canvas.drawCircle(goal, r * 1.35, edge);
    _star(canvas, goal, r * 0.8);
    for (final p in Seat.values) {
      final c = nestTeam[p] == 0 ? Tokens.colorZebrikyNestA : Tokens.colorZebrikyNestB;
      canvas.drawCircle(board.nest(p), r * 1.3, Paint()..color = Color(c));
      canvas.drawCircle(board.nest(p), r * 1.3, edge);
    }
    for (final e in jumps.entries) {
      e.value > e.key ? _ladder(canvas, f[e.key], f[e.value]) : _snake(canvas, e.key, e.value);
    }
  }

  void _star(Canvas canvas, Offset c, double r) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + math.pi * i / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * (i.isEven ? r : r * 0.45);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = const Color(Tokens.colorZebrikyFieldEdge));
  }

  void _ladder(Canvas canvas, Offset a, Offset b) {
    final r = board.fieldR;
    final d = b - a;
    final len = d.distance;
    final n = Offset(-d.dy / len, d.dx / len) * (r * 0.45);
    final rung = Paint()
      ..color = const Color(Tokens.colorZebrikyLadderRung)
      ..strokeWidth = r * 0.18
      ..strokeCap = StrokeCap.round;
    final steps = math.max(2, (len / (r * 0.8)).floor());
    for (var i = 1; i < steps; i++) {
      final p = a + d * (i / steps);
      canvas.drawLine(p - n, p + n, rung);
    }
    final rail = Paint()
      ..color = const Color(Tokens.colorZebrikyLadder)
      ..strokeWidth = r * 0.22
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(a - n, b - n, rail);
    canvas.drawLine(a + n, b + n, rail);
  }

  void _snake(Canvas canvas, int from, int to) {
    final r = board.fieldR;
    final pts = board.snake(from, to);
    final body = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      body.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(Tokens.colorZebrikySnake)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.55
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final stripe = Paint()..color = const Color(Tokens.colorZebrikySnakeStripe);
    for (var i = 2; i < pts.length - 1; i += 3) {
      canvas.drawCircle(pts[i], r * 0.14, stripe);
    }
    final head = pts.first;
    final dir = pts[1] - head;
    final u = dir / (dir.distance == 0 ? 1 : dir.distance);
    canvas.drawCircle(head, r * 0.5, Paint()..color = const Color(Tokens.colorZebrikySnake));
    final side = Offset(-u.dy, u.dx) * (r * 0.22);
    final eye = Paint()..color = const Color(Tokens.colorZebrikySnakeEye);
    canvas.drawCircle(head - u * (r * 0.12) + side, r * 0.09, eye);
    canvas.drawCircle(head - u * (r * 0.12) - side, r * 0.09, eye);
  }

  @override
  bool shouldRepaint(ZebrikyTablePainter old) => true;
}
