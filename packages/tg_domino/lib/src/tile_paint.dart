import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';

/// Draws domino tiles from code (L0): dots 0–6 or seven picture symbols (spec "Config"), backs from card_kit.
class DominoPainter {
  DominoPainter({required this.pictures});

  final bool pictures;
  final _tiles = TilePainter();

  /// World art: the tile body (`props.domino`) and the seven pictures (live pictures of the world's characters,
  /// spec "Sloty" `tiles`); a null entry is drawn by code.
  ui.Image? faceArt;
  final List<ui.Image?> pictureArt = List.filled(7, null);
  final Paint _p = Paint()..isAntiAlias = true;

  static const _symbols = [
    Tokens.colorDominoSym0,
    Tokens.colorDominoSym1,
    Tokens.colorDominoSym2,
    Tokens.colorDominoSym3,
    Tokens.colorDominoSym4,
    Tokens.colorDominoSym5,
    Tokens.colorDominoSym6,
  ];

  void back(Canvas canvas, Rect r) => _tiles.back(canvas, r);

  /// A tile in [r]: [first] on top (or left when [r] is wider than tall), [second] below (right).
  /// Pictures turn by [angle] around each half's centre (they face the viewer, 4.2).
  void face(Canvas canvas, Rect r, int first, int second, {double angle = 0}) {
    final vertical = r.height >= r.width;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.14));
    final body = faceArt;
    if (body != null) {
      canvas.save();
      canvas.clipRRect(rr);
      paintCover(canvas, body, r);
      canvas.restore();
    } else {
      canvas.drawRRect(rr, _p..color = const Color(Tokens.colorDominoFace));
    }
    final a = vertical
        ? Rect.fromLTRB(r.left, r.top, r.right, r.center.dy)
        : Rect.fromLTRB(r.left, r.top, r.center.dx, r.bottom);
    final b = vertical
        ? Rect.fromLTRB(r.left, r.center.dy, r.right, r.bottom)
        : Rect.fromLTRB(r.center.dx, r.top, r.right, r.bottom);
    _half(canvas, a, first, angle);
    _half(canvas, b, second, angle);
    final line = Paint()
      ..color = const Color(Tokens.colorDominoDivider)
      ..strokeWidth = r.shortestSide * 0.04;
    final inset = r.shortestSide * 0.12;
    if (vertical) {
      canvas.drawLine(Offset(r.left + inset, r.center.dy), Offset(r.right - inset, r.center.dy), line);
    } else {
      canvas.drawLine(Offset(r.center.dx, r.top + inset), Offset(r.center.dx, r.bottom - inset), line);
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorDominoEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.shortestSide * 0.05,
    );
  }

  void _half(Canvas canvas, Rect h, int n, double angle) {
    final s = h.shortestSide;
    final c = h.center;
    if (!pictures) {
      _p.color = const Color(Tokens.colorDominoPip);
      for (final (x, y) in _dots[n]) {
        canvas.drawCircle(c + Offset(x * s * 0.28, y * s * 0.28), s * 0.09, _p);
      }
      return;
    }
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final art = pictureArt[n];
    if (art != null) {
      paintRound(canvas, art, Offset.zero, s * 0.42);
    } else {
      _symbol(canvas, n, s * 0.36);
    }
    canvas.restore();
  }

  /// Symbol [n] of radius [r] around the origin.
  void _symbol(Canvas canvas, int n, double r) {
    _p.color = Color(_symbols[n]);
    Path poly(int k, double inner, {double turn = 0}) {
      final path = Path();
      final pts = inner > 0 ? 2 * k : k;
      for (var i = 0; i < pts; i++) {
        final rad = inner > 0 && i.isOdd ? r * inner : r;
        final t = -math.pi / 2 + turn + i * 2 * math.pi / pts;
        final p = Offset(rad * math.cos(t), rad * math.sin(t));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      return path..close();
    }

    switch (n) {
      case 0:
        canvas.drawCircle(Offset.zero, r * 0.85, _p);
      case 1:
        final heart = Path()
          ..moveTo(0, r * 0.9)
          ..cubicTo(-r * 1.3, -r * 0.1, -r * 0.6, -r * 1.1, 0, -r * 0.4)
          ..cubicTo(r * 0.6, -r * 1.1, r * 1.3, -r * 0.1, 0, r * 0.9);
        canvas.drawPath(heart, _p);
      case 2:
        canvas.drawPath(poly(5, 0.45), _p);
      case 3:
        canvas.drawPath(poly(3, 0), _p);
      case 4:
        final moon = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r * 0.9)),
          Path()..addOval(Rect.fromCircle(center: Offset(r * 0.45, -r * 0.3), radius: r * 0.75)),
        );
        canvas.drawPath(moon, _p);
      case 5:
        canvas.drawPath(poly(4, 0), _p);
      default:
        for (var i = 0; i < 5; i++) {
          final t = i * 2 * math.pi / 5;
          canvas.drawCircle(Offset(math.sin(t), -math.cos(t)) * r * 0.5, r * 0.4, _p);
        }
        canvas.drawCircle(Offset.zero, r * 0.3, Paint()..color = const Color(Tokens.colorDominoFace));
    }
  }

  /// Pip positions on a 3 × 3 grid (−1, 0, 1).
  static const _dots = <List<(int, int)>>[
    [],
    [(0, 0)],
    [(-1, -1), (1, 1)],
    [(-1, -1), (0, 0), (1, 1)],
    [(-1, -1), (1, -1), (-1, 1), (1, 1)],
    [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)],
    [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)],
  ];
}
