import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// Code-drawn pictures of Kdo dřív (spec "Sloty"): eight animal heads, marbles, number buttons and covers.
/// Everything faces up in the owner's frame; the caller turns the canvas for the top half.

final _p = Paint()..isAntiAlias = true;

Paint _c(int argb) => _p
  ..color = Color(argb)
  ..style = PaintingStyle.fill;

void _eyes(Canvas canvas, Offset c, double r, {double dy = -0.1, double gap = 0.32, double size = 0.13}) {
  for (final s in [-1.0, 1.0]) {
    final e = c + Offset(s * gap * r, dy * r);
    canvas.drawCircle(e, size * r, _c(Tokens.colorKdodrivEyeWhite));
    canvas.drawCircle(e + Offset(0, size * r * 0.2), size * r * 0.6, _c(Tokens.colorKdodrivEye));
  }
}

Path _tri(Offset a, Offset b, Offset c) => Path()
  ..moveTo(a.dx, a.dy)
  ..lineTo(b.dx, b.dy)
  ..lineTo(c.dx, c.dy)
  ..close();

/// Animal [kind] 0–7 (pig, rabbit, cat, mouse, bear, frog, chick, sheep) centred at [c], about [r] in radius.
void paintAnimal(Canvas canvas, int kind, Offset c, double r) {
  final h = r * 0.72;
  final hc = c + Offset(0, r * 0.12);
  Offset at(double x, double y) => hc + Offset(x * h, y * h);
  switch (kind % 8) {
    case 0: // pig
      for (final s in [-1.0, 1.0]) {
        canvas.drawPath(
          _tri(at(s * 0.35, -0.75), at(s * 0.95, -1.05), at(s * 0.85, -0.35)),
          _c(Tokens.colorKdodrivPigDark),
        );
      }
      canvas.drawCircle(hc, h, _c(Tokens.colorKdodrivPig));
      canvas.drawOval(
        Rect.fromCenter(center: at(0, 0.3), width: h * 0.8, height: h * 0.55),
        _c(Tokens.colorKdodrivPigDark),
      );
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(at(s * 0.16, 0.3), h * 0.08, _c(Tokens.colorKdodrivEye));
      }
      _eyes(canvas, hc, h, dy: -0.3);
    case 1: // rabbit
      for (final s in [-1.0, 1.0]) {
        final ear = Rect.fromCenter(center: at(s * 0.4, -1.15), width: h * 0.42, height: h * 1.2);
        canvas.drawOval(ear, _c(Tokens.colorKdodrivRabbit));
        canvas.drawOval(ear.deflate(h * 0.1), _c(Tokens.colorKdodrivRabbitInner));
      }
      canvas.drawCircle(hc, h, _c(Tokens.colorKdodrivRabbit));
      canvas.drawCircle(at(0, 0.25), h * 0.1, _c(Tokens.colorKdodrivRabbitInner));
      _eyes(canvas, hc, h);
    case 2: // cat
      for (final s in [-1.0, 1.0]) {
        canvas.drawPath(_tri(at(s * 0.2, -0.85), at(s * 0.85, -1.2), at(s * 0.9, -0.3)), _c(Tokens.colorKdodrivCat));
        canvas.drawPath(
          _tri(at(s * 0.4, -0.75), at(s * 0.78, -0.98), at(s * 0.8, -0.5)),
          _c(Tokens.colorKdodrivCatDark),
        );
      }
      canvas.drawCircle(hc, h, _c(Tokens.colorKdodrivCat));
      canvas.drawPath(_tri(at(-0.12, 0.2), at(0.12, 0.2), at(0, 0.34)), _c(Tokens.colorKdodrivEye));
      final whisker = Paint()
        ..color = const Color(Tokens.colorKdodrivInk)
        ..strokeWidth = h * 0.05
        ..style = PaintingStyle.stroke;
      for (final s in [-1.0, 1.0]) {
        canvas.drawLine(at(s * 0.25, 0.35), at(s * 0.95, 0.25), whisker);
        canvas.drawLine(at(s * 0.25, 0.42), at(s * 0.95, 0.5), whisker);
      }
      _eyes(canvas, hc, h);
    case 3: // mouse
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(at(s * 0.75, -0.75), h * 0.5, _c(Tokens.colorKdodrivMouse));
        canvas.drawCircle(at(s * 0.75, -0.75), h * 0.32, _c(Tokens.colorKdodrivMouseInner));
      }
      canvas.drawCircle(hc, h * 0.9, _c(Tokens.colorKdodrivMouse));
      canvas.drawCircle(at(0, 0.35), h * 0.12, _c(Tokens.colorKdodrivMouseInner));
      _eyes(canvas, hc, h);
    case 4: // bear
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(at(s * 0.7, -0.72), h * 0.32, _c(Tokens.colorKdodrivBear));
        canvas.drawCircle(at(s * 0.7, -0.72), h * 0.16, _c(Tokens.colorKdodrivBearLight));
      }
      canvas.drawCircle(hc, h, _c(Tokens.colorKdodrivBear));
      canvas.drawOval(
        Rect.fromCenter(center: at(0, 0.35), width: h * 0.8, height: h * 0.6),
        _c(Tokens.colorKdodrivBearLight),
      );
      canvas.drawOval(
        Rect.fromCenter(center: at(0, 0.22), width: h * 0.3, height: h * 0.2),
        _c(Tokens.colorKdodrivEye),
      );
      _eyes(canvas, hc, h, dy: -0.25);
    case 5: // frog
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(at(s * 0.5, -0.65), h * 0.38, _c(Tokens.colorKdodrivFrog));
      }
      canvas.drawOval(Rect.fromCenter(center: hc, width: h * 2.1, height: h * 1.6), _c(Tokens.colorKdodrivFrog));
      final mouth = Paint()
        ..color = const Color(Tokens.colorKdodrivFrogDark)
        ..strokeWidth = h * 0.09
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(center: at(0, 0.05), width: h * 1.3, height: h * 0.7),
        0.3,
        math.pi - 0.6,
        false,
        mouth,
      );
      _eyes(canvas, hc, h, dy: -0.68, gap: 0.5, size: 0.2);
    case 6: // chick
      canvas.drawPath(_tri(at(-0.1, -0.95), at(0.05, -1.3), at(0.15, -0.9)), _c(Tokens.colorKdodrivBeak));
      canvas.drawCircle(hc, h, _c(Tokens.colorKdodrivChick));
      canvas.drawPath(_tri(at(-0.22, 0.12), at(0.22, 0.12), at(0, 0.45)), _c(Tokens.colorKdodrivBeak));
      _eyes(canvas, hc, h, dy: -0.2, gap: 0.36);
    default: // sheep
      for (var i = 0; i < 10; i++) {
        final a = i * 2 * math.pi / 10;
        canvas.drawCircle(hc + Offset.fromDirection(a, h * 0.78), h * 0.36, _c(Tokens.colorKdodrivSheep));
      }
      canvas.drawCircle(hc, h * 0.85, _c(Tokens.colorKdodrivSheep));
      for (final s in [-1.0, 1.0]) {
        canvas.drawOval(
          Rect.fromCenter(center: at(s * 0.62, -0.05), width: h * 0.4, height: h * 0.22),
          _c(Tokens.colorKdodrivSheepFace),
        );
      }
      canvas.drawOval(
        Rect.fromCenter(center: at(0, 0.08), width: h * 0.95, height: h * 1.15),
        _c(Tokens.colorKdodrivSheepFace),
      );
      _eyes(canvas, at(0, 0.08), h, dy: -0.1, gap: 0.24, size: 0.12);
  }
}

/// A rounded tile at [rect]: the [fill] face, an edge and an optional [ring] (right, wrong, hint).
void paintTile(Canvas canvas, Rect rect, {required int fill, int? ring}) {
  final rr = RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide * 0.16));
  if (ring != null) canvas.drawRRect(rr.inflate(rect.shortestSide * 0.06), _c(ring));
  canvas.drawRRect(rr, _c(Tokens.colorKdodrivFrameEdge));
  canvas.drawRRect(rr.deflate(rect.shortestSide * 0.04), _c(fill));
}

/// A covered tile (the challenge is not out yet).
void paintCover(Canvas canvas, Rect rect) {
  paintTile(canvas, rect, fill: Tokens.colorKdodrivCover);
  canvas.drawCircle(rect.center, rect.shortestSide * 0.16, _c(Tokens.colorKdodrivCoverPattern));
}

/// A marble seen from above.
void paintMarble(Canvas canvas, Offset c, double r) {
  canvas.drawCircle(c + Offset(r * 0.12, r * 0.18), r, _c(Tokens.colorFigureShadow));
  canvas.drawCircle(c, r, _c(Tokens.colorKdodrivMarble));
  canvas.drawCircle(c - Offset(r * 0.35, r * 0.35), r * 0.3, _c(Tokens.colorKdodrivMarbleShine));
}

/// A number button: the digit and as many dots under it (no reading needed beyond digits and dots).
void paintNumber(Canvas canvas, Rect rect, int n, {int? ring}) {
  paintTile(canvas, rect, fill: Tokens.colorKdodrivButton, ring: ring);
  final s = rect.shortestSide;
  final tp = TextPainter(
    text: TextSpan(
      text: '$n',
      style: TextStyle(color: const Color(Tokens.colorKdodrivInk), fontSize: s * 0.5, fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, rect.top + s * 0.36 - tp.height / 2));
  tp.dispose();
  final perRow = n <= 5 ? n : (n + 1) ~/ 2;
  final dot = math.min(s * 0.07, s * 0.8 / (perRow * 2.4));
  for (var i = 0; i < n; i++) {
    final row = i ~/ perRow, col = i % perRow;
    final inRow = row == 0 ? perRow : n - perRow;
    final x = rect.center.dx + (col - (inRow - 1) / 2) * dot * 2.4;
    canvas.drawCircle(Offset(x, rect.top + s * 0.72 + row * dot * 2.4), dot, _c(Tokens.colorKdodrivMarble));
  }
}
