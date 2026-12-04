import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// The pulling field in physical table coordinates: the rope runs from the top edge to the bottom edge, the
/// physical bottom seat's line is below the centre, the top seat's above it (specs/games/pretahovana.md "Naproti").
class RopeField {
  RopeField(this.size, {required this.lineShare, required this.figureShare});

  final Size size;
  final double lineShare, figureShare;

  double get cx => size.width / 2;
  double get cy => size.height / 2;

  /// Centre to a line in px.
  double get line => size.height * lineShare;
  double get figureH => size.height * figureShare;

  /// Which physical half a table point belongs to: the bottom half is the bottom seat's (index 0).
  bool isBottom(Offset local) => local.dy >= cy;

  /// Where the figure [i] (0 = nearest the centre) of the bottom ([bottom]) or top team stands, with the rope
  /// pulled down by [shift] px. Figures stand on their feet facing their own seat, so the feet are the far end.
  Offset feet(bool bottom, int i, double shift) {
    final along = line + figureH * 1.05 + i * figureH * 0.8;
    final side = (i.isEven ? 1 : -1) * size.width * 0.09;
    return Offset(cx + (bottom ? side : -side), cy + (bottom ? along : -along) + shift);
  }
}

/// Grass of both halves, the lines, the rope and its ribbon; the figures on top.
class RopePainter extends CustomPainter {
  RopePainter({
    required this.field,
    required this.shift,
    required this.figures,
    required this.painter,
    required this.timeS,
  });

  final RopeField field;

  /// The ribbon's offset from the centre in px (+ = down).
  final double shift;
  final List<FigureInstance> figures;
  final FigurePainter painter;
  final double timeS;

  @override
  void paint(Canvas canvas, Size size) {
    final f = field;
    canvas.drawRect(Offset.zero & Size(size.width, f.cy), Paint()..color = const Color(Tokens.colorPretahovanaGrassB));
    canvas.drawRect(
      Rect.fromLTRB(0, f.cy, size.width, size.height),
      Paint()..color = const Color(Tokens.colorPretahovanaGrassA),
    );
    // The mud in the middle and the two lines a seat pulls the ribbon over.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(f.cx, f.cy), width: size.width * 0.5, height: f.line * 0.5),
      Paint()..color = const Color(Tokens.colorPretahovanaMud),
    );
    final linePaint = Paint()
      ..color = const Color(Tokens.colorPretahovanaLine)
      ..strokeWidth = math.max(3, size.width * 0.015);
    for (final y in [f.cy - f.line, f.cy + f.line]) {
      canvas.drawLine(Offset(size.width * 0.12, y), Offset(size.width * 0.88, y), linePaint);
    }
    // The rope with its twist marks, shifted as a whole.
    final w = math.max(4.0, size.width * 0.03);
    canvas.drawLine(
      Offset(f.cx, 0),
      Offset(f.cx, size.height),
      Paint()
        ..color = const Color(Tokens.colorPretahovanaRope)
        ..strokeWidth = w,
    );
    final twist = Paint()
      ..color = const Color(Tokens.colorPretahovanaRopeDark)
      ..strokeWidth = w * 0.25;
    final step = w * 1.6;
    final phase = shift % step;
    for (var y = -step + phase; y < size.height + step; y += step) {
      canvas.drawLine(Offset(f.cx - w / 2, y), Offset(f.cx + w / 2, y + w * 0.6), twist);
    }
    final ribbon = Offset(f.cx, f.cy + shift);
    final r = Path()
      ..moveTo(ribbon.dx - w * 0.6, ribbon.dy - w * 0.5)
      ..lineTo(ribbon.dx - w * 2.4, ribbon.dy - w * 1.4)
      ..lineTo(ribbon.dx - w * 2.4, ribbon.dy + w * 1.4)
      ..lineTo(ribbon.dx - w * 0.6, ribbon.dy + w * 0.5)
      ..lineTo(ribbon.dx + w * 0.6, ribbon.dy + w * 0.5)
      ..lineTo(ribbon.dx + w * 2.4, ribbon.dy + w * 1.4)
      ..lineTo(ribbon.dx + w * 2.4, ribbon.dy - w * 1.4)
      ..lineTo(ribbon.dx + w * 0.6, ribbon.dy - w * 0.5)
      ..close();
    canvas.drawPath(r, Paint()..color = const Color(Tokens.colorPretahovanaRibbon));
    painter.paint(canvas, figures, timeS: timeS, heightDp: f.figureH);
  }

  @override
  bool shouldRepaint(RopePainter old) => true;
}
