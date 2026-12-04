import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board.dart';
import 'rules.dart';

/// Shell colours of snails 0..5 = faces 1..6 of the colour die (spec "Sloty").
const sneciLaneColors = [
  Color(Tokens.colorSneciLane1),
  Color(Tokens.colorSneciLane2),
  Color(Tokens.colorSneciLane3),
  Color(Tokens.colorSneciLane4),
  Color(Tokens.colorSneciLane5),
  Color(Tokens.colorSneciLane6),
];

/// The world's art for the table (specs/pack.md): ground, rim, the two field shades and the snail (role `racer`).
/// Any null part is drawn by code (L0).
typedef SneciArt = ({ui.Image? table, ui.Image? edge, ui.Image? light, ui.Image? dark, SpriteSheet? snail});

/// The colour die of a seat as drawn now: the face, a spin, a hop and whether it waits for a tap.
typedef SneciDieLook = ({int face, double angle, double lift, bool ready});

/// A snail as drawn now: its field (fractional while it crawls) and a bounce 0..1 (picked or winning).
typedef SneciSnailLook = ({double pos, double bounce});

/// The flat table drawn by code (L0, specs/games/sneci.md "Sloty"): ground, six coloured lanes with fields,
/// the finish, the snails with their owners' marks, and each seat's colour die upright on its corner.
class SneciTablePainter extends CustomPainter {
  SneciTablePainter({
    required this.board,
    required this.projection,
    required this.thickness,
    required this.snails,
    required this.ownerTeam,
    required this.dice,
    this.highlight,
    this.art,
  });

  /// World art; null draws everything by code.
  final SneciArt? art;

  final SneciBoard board;
  final TableProjection projection;
  final double thickness;
  final List<SneciSnailLook> snails;

  /// The team (0 = rules seat A, 1 = B) owning each snail; null = free.
  final List<int?> ownerTeam;
  final Map<Seat, SneciDieLook> dice;

  /// A lane to ring (the hint's snail).
  final int? highlight;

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
    for (var i = 0; i < sneciSnails; i++) {
      _snail(canvas, i);
    }
    canvas.restore();
    for (final p in Seat.values) {
      final look = dice[p]!;
      final at = board.die(p);
      final k = pr.depthScale(at);
      paintColorDie(
        canvas,
        pr.toScreen(at) - Offset(0, look.lift * board.dieSide * 0.5 * k),
        board.dieSide * k,
        look.face,
        angle: look.angle,
        held: look.ready,
      );
    }
  }

  void _flat(Canvas canvas) {
    final s = board.side;
    final r = board.cell * 0.2;
    final rim = RRect.fromRectAndRadius(Rect.fromLTWH(-r, -r, s + 2 * r, s + 2 * r), Radius.circular(r * 3));
    final ground = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s, s), Radius.circular(r * 2));
    final edgeArt = art?.edge, tableArt = art?.table;
    if (edgeArt != null) {
      paintTexture(canvas, edgeArt, rim.outerRect, rrect: rim, tile: s / 3);
    } else {
      canvas.drawRRect(rim, Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    if (tableArt != null) {
      paintTexture(canvas, tableArt, ground.outerRect, rrect: ground);
    } else {
      canvas.drawRRect(ground, Paint()..color = const Color(Tokens.colorSneciGround));
    }
    final line = Paint()
      ..color = const Color(Tokens.colorSneciLine)
      ..style = PaintingStyle.stroke
      ..strokeWidth = board.cell * 0.04;
    for (var i = 0; i < sneciSnails; i++) {
      final lane = board.lane(i);
      for (var f = 0; f <= board.length; f++) {
        final cell = Rect.fromLTWH(lane.left + board.fieldW * f, lane.top, board.fieldW, board.laneH).deflate(1);
        final c = f == board.length
            ? Tokens.colorSneciFinish
            : ((f + i).isEven ? Tokens.colorSneciField : Tokens.colorSneciFieldAlt);
        final shade = f == board.length ? null : ((f + i).isEven ? art?.light : art?.dark);
        if (shade != null) {
          paintCover(canvas, shade, cell);
        } else {
          canvas.drawRect(cell, Paint()..color = Color(c));
        }
      }
      // The lane's colour runs as a groove along the fields.
      final groove = Paint()
        ..color = sneciLaneColors[i]
        ..strokeWidth = board.laneH * 0.12
        ..strokeCap = StrokeCap.round;
      final y = lane.center.dy;
      canvas.drawLine(Offset(lane.left + board.fieldW * 0.3, y), Offset(lane.right - board.fieldW * 1.2, y), groove);
      canvas.drawRect(lane, line);
      final team = ownerTeam[i];
      if (team != null) _flag(canvas, lane, team);
      if (highlight == i) {
        canvas.drawRect(
          lane.deflate(board.cell * 0.05),
          Paint()
            ..color = const Color(Tokens.colorBoardSelected)
            ..style = PaintingStyle.stroke
            ..strokeWidth = board.cell * 0.1,
        );
      }
    }
    final fx = board.track.left + board.fieldW * board.length;
    canvas.drawLine(Offset(fx, board.track.top), Offset(fx, board.track.bottom), line..strokeWidth = board.cell * 0.1);
  }

  /// A pennant in the owner's team colour at the start of the lane.
  void _flag(Canvas canvas, Rect lane, int team) {
    final h = board.laneH;
    final x = lane.left + board.fieldW * 0.12, y = lane.top + h * 0.12;
    final pole = Paint()
      ..color = const Color(Tokens.colorSneciLine)
      ..strokeWidth = h * 0.05;
    canvas.drawLine(Offset(x, y), Offset(x, y + h * 0.76), pole);
    final cloth = Path()
      ..moveTo(x, y)
      ..lineTo(x + h * 0.4, y + h * 0.16)
      ..lineTo(x, y + h * 0.32)
      ..close();
    canvas.drawPath(cloth, Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB));
    canvas.drawPath(
      cloth,
      Paint()
        ..color = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.03,
    );
  }

  /// A snail by code (L0): a soft body facing the finish, eye stalks, a shell in the lane colour, and on the shell
  /// a disc in the owner's team colour.
  void _snail(Canvas canvas, int i) {
    final look = snails[i];
    final u = board.cell * 0.86;
    final c = board.at(i, look.pos) - Offset(0, u * 0.12 * math.sin(look.bounce * math.pi));
    final sheet = art?.snail;
    if (sheet != null) {
      _racer(canvas, sheet, i, c, u);
      return;
    }
    final edge = Paint()
      ..color = const Color(Tokens.colorSneciBodyEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.04
      ..strokeCap = StrokeCap.round;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(c.dx - u * 0.44, c.dy + u * 0.06, c.dx + u * 0.42, c.dy + u * 0.3),
      Radius.circular(u * 0.12),
    );
    canvas.drawRRect(body, Paint()..color = const Color(Tokens.colorSneciBody));
    canvas.drawRRect(body, edge);
    final head = Offset(c.dx + u * 0.34, c.dy + u * 0.06);
    canvas.drawCircle(head, u * 0.13, Paint()..color = const Color(Tokens.colorSneciBody));
    canvas.drawCircle(head, u * 0.13, edge);
    final eye = Paint()..color = const Color(Tokens.colorSneciEye);
    for (final d in [-0.08, 0.06]) {
      final tip = head + Offset(u * (0.06 + d), -u * 0.26);
      canvas.drawLine(head + Offset(u * d * 0.5, -u * 0.08), tip, edge);
      canvas.drawCircle(tip, u * 0.05, eye);
    }
    final shellC = Offset(c.dx - u * 0.1, c.dy - u * 0.04);
    final shellR = u * 0.3;
    canvas.drawCircle(shellC, shellR, Paint()..color = sneciLaneColors[i]);
    canvas.drawCircle(shellC, shellR, edge);
    final spiral = Path();
    for (var k = 0; k <= 24; k++) {
      final a = k / 24 * math.pi * 3.2;
      final p = shellC + Offset(math.cos(a), math.sin(a)) * (shellR * (0.85 - k / 24 * 0.75));
      k == 0 ? spiral.moveTo(p.dx, p.dy) : spiral.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(spiral, edge);
    final team = ownerTeam[i];
    if (team != null) {
      final mark = shellC + Offset(0, -shellR * 0.02);
      canvas.drawCircle(mark, shellR * 0.38, Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB));
      canvas.drawCircle(mark, shellR * 0.38, edge);
    }
  }

  /// The world's snail on a pad in its lane colour, with the owner's team disc above it.
  void _racer(Canvas canvas, SpriteSheet sheet, int i, Offset c, double u) {
    final feet = c + Offset(0, u * 0.32);
    final pad = Rect.fromCenter(center: feet, width: u * 0.95, height: u * 0.34);
    canvas.drawOval(pad, Paint()..color = sneciLaneColors[i]);
    canvas.drawOval(
      pad,
      Paint()
        ..color = const Color(Tokens.colorSneciBodyEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = u * 0.04,
    );
    paintFigure(canvas, sheet, feet, u * 0.8, shadow: true);
    final team = ownerTeam[i];
    if (team != null) {
      final mark = c + Offset(-u * 0.36, -u * 0.3);
      canvas.drawCircle(mark, u * 0.12, Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB));
      canvas.drawCircle(
        mark,
        u * 0.12,
        Paint()
          ..color = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.04,
      );
    }
  }

  @override
  bool shouldRepaint(SneciTablePainter old) => true;
}

/// The colour die (10) by code: a rounded cube in the colour of [face] (1..6), no digits, so it never turns to
/// the thrower; [held] rings it when it waits for a tap.
void paintColorDie(Canvas canvas, Offset c, double side, int face, {double angle = 0, bool held = false}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(angle);
  final r = Rect.fromCenter(center: Offset.zero, width: side, height: side);
  final rr = RRect.fromRectAndRadius(r, Radius.circular(side * 0.2));
  canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorDiceBody));
  canvas.drawRRect(
    RRect.fromRectAndRadius(r.deflate(side * 0.14), Radius.circular(side * 0.14)),
    Paint()..color = sneciLaneColors[(face - 1).clamp(0, sneciSnails - 1)],
  );
  canvas.drawRRect(
    rr,
    Paint()
      ..color = const Color(Tokens.colorDiceEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * 0.05,
  );
  if (held) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.inflate(side * 0.08), Radius.circular(side * 0.26)),
      Paint()
        ..color = const Color(Tokens.colorDiceHeld)
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.08,
    );
  }
  canvas.restore();
}
