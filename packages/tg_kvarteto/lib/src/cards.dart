import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';

/// Quartet colours `color.kvarteto.q1…q8` (specs/games/kvarteto.md, Sloty).
const kvartetoColors = [
  Color(Tokens.colorKvartetoQ1),
  Color(Tokens.colorKvartetoQ2),
  Color(Tokens.colorKvartetoQ3),
  Color(Tokens.colorKvartetoQ4),
  Color(Tokens.colorKvartetoQ5),
  Color(Tokens.colorKvartetoQ6),
  Color(Tokens.colorKvartetoQ7),
  Color(Tokens.colorKvartetoQ8),
];

/// Draws Kvarteto card faces by code (L0): the quartet is a colour and a shape, the member is how many shapes
/// (1–4) and which of four dots at the bottom is filled. Upright in [Rect]; callers rotate the canvas.
///
/// With a world pack each quartet is a family: one character of the world ([pictures], see [kvartetoCharacter])
/// fills the upper part, the member's 1–4 shapes sit in a row under it.
class KvartetoCardPainter {
  final Paint _p = Paint()..isAntiAlias = true;

  /// The family picture of each quartet from the world pack; a quartet without one is drawn by code.
  final Map<int, ui.Image> pictures = {};

  void face(Canvas canvas, Rect r, int card) {
    final q = card ~/ 4, m = card % 4;
    final color = kvartetoColors[q % kvartetoColors.length];
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12));
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardFrame));
    final inner = r.deflate(r.width * 0.08);
    final band = RRect.fromRectAndRadius(inner, Radius.circular(r.width * 0.07));
    canvas.drawRRect(band, _p..color = Color.lerp(color, const Color(Tokens.colorKvartetoPaper), 0.7)!);
    final art = pictures[q];
    if (art != null) {
      // The family's character, framed in the quartet colour, then the member's shapes in a row.
      final pic = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          inner.left,
          inner.top,
          inner.right,
          inner.bottom - inner.height * 0.36,
        ).deflate(inner.width * 0.06),
        Radius.circular(r.width * 0.06),
      );
      canvas.save();
      canvas.clipRRect(pic);
      paintCover(canvas, art, pic.outerRect, keepTop: true);
      canvas.restore();
      canvas.drawRRect(
        pic,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = inner.width * 0.05,
      );
      final s = inner.width * 0.085;
      final y = inner.bottom - inner.height * 0.25;
      for (var i = 0; i <= m; i++) {
        _shape(canvas, q, Offset(inner.center.dx + (i - m / 2) * s * 2.4, y), s, color);
      }
    } else {
      // Members: 1–4 shapes in the upper part.
      final area = Rect.fromLTRB(inner.left, inner.top, inner.right, inner.bottom - inner.height * 0.2);
      final s = math.min(area.width, area.height) * (m == 0 ? 0.36 : 0.22);
      for (final c in _spots(area, m + 1)) {
        _shape(canvas, q, c, s, color);
      }
    }
    // Four dots: the member's is filled.
    final dotR = inner.width * 0.07;
    final y = inner.bottom - inner.height * 0.1;
    for (var i = 0; i < 4; i++) {
      final c = Offset(inner.left + inner.width * (0.2 + 0.2 * i), y);
      if (i == m) {
        canvas.drawCircle(c, dotR, _p..color = color);
      }
      canvas.drawCircle(
        c,
        dotR,
        Paint()
          ..color = const Color(Tokens.colorKvartetoInk)
          ..style = PaintingStyle.stroke
          ..strokeWidth = dotR * 0.35,
      );
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardFrameEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.03,
    );
  }

  /// A small token of quartet [q] (a laid-down quartet): the shape on its colour.
  void badge(Canvas canvas, Rect r, int q) {
    final color = kvartetoColors[q % kvartetoColors.length];
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.15));
    for (var i = 3; i >= 1; i--) {
      final off = Offset(r.width * 0.06 * i, -r.height * 0.04 * i);
      canvas.drawRRect(rr.shift(off), _p..color = const Color(Tokens.colorCardFrameEdge));
    }
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardFrame));
    canvas.drawRRect(
      rr.deflate(r.shortestSide * 0.08),
      _p..color = Color.lerp(color, const Color(Tokens.colorKvartetoPaper), 0.6)!,
    );
    _shape(canvas, q, r.center, r.shortestSide * 0.3, color);
  }

  static List<Offset> _spots(Rect a, int n) {
    final c = a.center, dx = a.width * 0.22, dy = a.height * 0.22;
    return switch (n) {
      1 => [c],
      2 => [c - Offset(0, dy), c + Offset(0, dy)],
      3 => [c - Offset(0, dy), c + Offset(-dx, dy), c + Offset(dx, dy)],
      _ => [c + Offset(-dx, -dy), c + Offset(dx, -dy), c + Offset(-dx, dy), c + Offset(dx, dy)],
    };
  }

  /// Shape of quartet [q]: circle, square, triangle, diamond, star, heart, hexagon, cross.
  void _shape(Canvas canvas, int q, Offset c, double s, Color color) {
    final fill = _p..color = color;
    Path poly(List<Offset> pts) => Path()..addPolygon([for (final p in pts) c + p * s], true);
    Path ring(int n, double start, {double inner = 1}) => poly([
      for (var i = 0; i < n * (inner < 1 ? 2 : 1); i++)
        Offset.fromDirection(start + i * math.pi * 2 / (n * (inner < 1 ? 2 : 1)), inner < 1 && i.isOdd ? inner : 1),
    ]);
    final path = switch (q % 8) {
      0 => Path()..addOval(Rect.fromCircle(center: c, radius: s)),
      1 => Path()..addRect(Rect.fromCircle(center: c, radius: s * 0.85)),
      2 => ring(3, -math.pi / 2),
      3 => ring(4, -math.pi / 2),
      4 => ring(5, -math.pi / 2, inner: 0.45),
      5 => _heart(c, s),
      6 => ring(6, 0),
      _ => poly(const [
        Offset(-0.3, -1),
        Offset(0.3, -1),
        Offset(0.3, -0.3),
        Offset(1, -0.3),
        Offset(1, 0.3),
        Offset(0.3, 0.3),
        Offset(0.3, 1),
        Offset(-0.3, 1),
        Offset(-0.3, 0.3),
        Offset(-1, 0.3),
        Offset(-1, -0.3),
        Offset(-0.3, -0.3),
      ]),
    };
    canvas.drawPath(path, fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(Tokens.colorKvartetoInk)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.12,
    );
  }

  static Path _heart(Offset c, double s) => Path()
    ..moveTo(c.dx, c.dy + s)
    ..cubicTo(c.dx - s * 1.4, c.dy, c.dx - s * 0.8, c.dy - s * 1.1, c.dx, c.dy - s * 0.4)
    ..cubicTo(c.dx + s * 0.8, c.dy - s * 1.1, c.dx + s * 1.4, c.dy, c.dx, c.dy + s)
    ..close();
}

const _familyRoles = [Role.pawn, Role.runner, Role.heavy, Role.sage, Role.queen, Role.king];

/// The world character of quartet [q] (a family): teams alternate, roles go pawn, runner, heavy, sage, …
(int, Role) kvartetoCharacter(int q) => (q % 2, _familyRoles[(q ~/ 2) % _familyRoles.length]);
