import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'grid.dart';

/// A pawn of the owner's team in every claimed box (Farma via the skin, else L0). Boxes in [arriving] hop in with
/// progress [arriveT] (0 = not there yet).
List<FigureInstance> boxFigures(
  TeckyView view,
  String boxes, {
  required List<int> arriving,
  required double arriveT,
  required double Function(Seat owner) facing,
  required ({String clip, double clipT, String bubble, double bubbleT}) Function(int box) cue,
}) {
  final out = <FigureInstance>[];
  for (var b = 0; b < boxes.length; b++) {
    if (boxes[b] == '.') continue;
    final arrives = arriving.contains(b);
    if (arrives && arriveT <= 0) continue;
    final owner = Seat.fromId(boxes[b]);
    final stand = view.stand(b);
    final c = cue(b);
    out.add(
      FigureInstance(
        team: owner == Seat.a ? 0 : 1,
        role: Role.pawn,
        feet: stand.feet,
        scale: stand.scale,
        facing: facing(owner),
        phase: b / boxes.length,
        hop: arrives && arriveT < 1 ? arriveT : 0,
        alpha: arrives ? arriveT : 1,
        clip: c.clip,
        clipT: c.clipT,
        bubble: c.bubble,
        bubbleT: c.bubbleT,
      ),
    );
  }
  return out;
}

/// The dot grid in a [side]² table, in rules coordinates (seat A at the bottom, dot row 0 at B's edge), with the
/// physical [flip] (4.7) and the seesaw [projection] (4.8). [margin] is the free border around the dots, in boxes.
class TeckyView {
  TeckyView(this.side, this.n, {required this.margin, required this.flip, required this.projection});

  final double side;
  final int n;
  final double margin;
  final bool flip;
  final TableProjection projection;

  TeckyGrid get grid => TeckyGrid(n);

  /// Side of one box in dp (flat).
  double get box => side / (n + 2 * margin);

  Offset dot(int r, int c) => Offset((margin + c) * box, (margin + r) * box);

  (Offset, Offset) ends(int e) {
    final ((r1, c1), (r2, c2)) = grid.dots(e);
    return (dot(r1, c1), dot(r2, c2));
  }

  Offset edgeMid(int e) {
    final (p, q) = ends(e);
    return (p + q) / 2;
  }

  Offset boxCenter(int b) => dot(b ~/ n, b % n) + Offset(box / 2, box / 2);

  /// Rules point → physical flat point.
  Offset physical(Offset rules) => flip ? Offset(side - rules.dx, side - rules.dy) : rules;

  Offset screen(Offset rules) => projection.toScreen(physical(rules));

  /// Table-local screen point → rules point.
  Offset rules(Offset local) => physical(projection.toBoard(local));

  /// The edge nearest to [local] within half a box (a diamond around each line, 4.1) when it is still free, else −1:
  /// a tap on a drawn line does nothing instead of drawing its neighbour.
  int edgeAt(Offset local, String lines) {
    final p = rules(local);
    var best = -1;
    var bestD = box * 0.5;
    for (var e = 0; e < lines.length; e++) {
      final (a, b) = ends(e);
      final d = _segmentDistance(p, a, b);
      if (d < bestD) {
        best = e;
        bestD = d;
      }
    }
    return best >= 0 && lines[best] == '.' ? best : -1;
  }

  static double _segmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / ab.distanceSquared).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance;
  }

  /// A figure standing in box [b]: feet on screen and depth scale.
  ({Offset feet, double scale}) stand(int b) {
    final at = boxCenter(b);
    final scale = projection.depthScale(physical(at));
    return (feet: screen(at) + Offset(0, box * 0.3 * scale), scale: scale);
  }
}

/// Draws the tilted board: stand, edge, paper, claimed boxes, grooves, lines in team colours and dots (L0).
class TeckyBoardPainter extends CustomPainter {
  TeckyBoardPainter({
    required this.view,
    required this.thickness,
    required this.lines,
    required this.boxes,
    this.newEdge = -1,
    this.grow = 1,
    this.picked = -1,
    this.hint = -1,
  });

  final TeckyView view;
  final double thickness;
  final String lines, boxes;

  /// The line drawn last and how far it has grown (0–1).
  final int newEdge;
  final double grow;
  final int picked, hint;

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
    final bx = view.box;
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(Tokens.colorBoardEdge));
    canvas.drawRect(
      Rect.fromLTWH(bx * 0.08, bx * 0.08, s - bx * 0.16, s - bx * 0.16),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    for (var b = 0; b < boxes.length; b++) {
      if (boxes[b] == '.') continue;
      final team = boxes[b] == 'a' ? Tokens.colorTeamA : Tokens.colorTeamB;
      canvas.drawRect(
        Rect.fromCenter(center: view.boxCenter(b), width: bx * 0.9, height: bx * 0.9),
        Paint()..color = Color(team).withValues(alpha: 0.55),
      );
    }
    final groove = Paint()
      ..color = const Color(Tokens.colorBoardGroove)
      ..strokeWidth = bx * 0.05
      ..strokeCap = StrokeCap.round;
    final outline = Paint()
      ..color = const Color(Tokens.colorBoardDot)
      ..strokeWidth = bx * 0.13
      ..strokeCap = StrokeCap.round;
    for (var e = 0; e < lines.length; e++) {
      var (p, q) = view.ends(e);
      if (lines[e] == '.') {
        if (e == picked || e == hint) {
          final mark = Paint()
            ..color = Color(e == hint ? Tokens.colorUiAccent : Tokens.colorBoardSelected)
            ..strokeWidth = bx * 0.14
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(p, q, mark);
        } else {
          canvas.drawLine(p, q, groove);
        }
        continue;
      }
      if (e == newEdge) q = Offset.lerp(p, q, grow)!;
      final fill = Paint()
        ..color = Color(lines[e] == 'a' ? Tokens.colorTeamA : Tokens.colorTeamB)
        ..strokeWidth = bx * 0.08
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p, q, outline);
      canvas.drawLine(p, q, fill);
    }
    final dot = Paint()..color = const Color(Tokens.colorBoardDot);
    for (var r = 0; r <= view.n; r++) {
      for (var c = 0; c <= view.n; c++) {
        canvas.drawCircle(view.dot(r, c), bx * 0.09, dot);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TeckyBoardPainter old) => true;
}
