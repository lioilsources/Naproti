import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';

/// Faces of the number cards (specs/games/prebijena.md, Naproti): point-symmetric like every playing card (4.2),
/// the value in two opposite corners and as many suit symbols in the middle. Drawn by code (L0).
class NumberCardPainter {
  final Paint _p = Paint()..isAntiAlias = true;
  final Map<(int, int, int), TextPainter> _labels = {};

  static const _suits = [
    Tokens.colorPrebijenaSuit0,
    Tokens.colorPrebijenaSuit1,
    Tokens.colorPrebijenaSuit2,
    Tokens.colorPrebijenaSuit3,
  ];

  Color suitColor(int suit) => Color(_suits[suit % _suits.length]);

  void face(Canvas canvas, Rect r, {required int value, required int suit}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.1));
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardFrame));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardFrameEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.03,
    );
    final label = _label(value, suit, (r.height * 0.17).round());
    final corner = Offset(r.width * 0.08, r.height * 0.04);
    for (final turn in [0.0, math.pi]) {
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(turn);
      label.paint(canvas, Offset(-r.width / 2, -r.height / 2) + corner);
      canvas.restore();
    }
    final inner = Rect.fromCenter(center: r.center, width: r.width * 0.56, height: r.height * 0.62);
    final spots = pipSpots(value);
    final rows = spots.map((s) => s.dy).toSet().length;
    final size = math.min(inner.width * 0.36, inner.height / math.max(rows, 2) * 0.62);
    for (final s in spots) {
      canvas.save();
      canvas.translate(inner.center.dx + s.dx * inner.width / 2, inner.center.dy + s.dy * inner.height / 2);
      // Pips in the lower half stand on their heads, as on real cards.
      if (s.dy > 0 || (s.dy == 0 && s.dx > 0)) canvas.rotate(math.pi);
      pip(canvas, size, suit);
      canvas.restore();
    }
  }

  TextPainter _label(int value, int suit, int px) => _labels.putIfAbsent(
    (value, suit, px),
    () => TextPainter(
      text: TextSpan(
        text: '$value',
        style: TextStyle(color: suitColor(suit), fontSize: px.toDouble(), fontWeight: FontWeight.w800, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  /// One suit symbol of [size] centred on the origin: heart, leaf, acorn, ball (the Czech suits).
  void pip(Canvas canvas, double size, int suit) {
    final s = size / 2;
    final color = suitColor(suit);
    final ink = Paint()
      ..color = const Color(Tokens.colorPrebijenaInk)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.16
      ..strokeCap = StrokeCap.round;
    switch (suit % 4) {
      case 0:
        final heart = Path()
          ..moveTo(0, s * 0.95)
          ..cubicTo(-s * 1.3, s * 0.05, -s * 0.75, -s * 1.05, 0, -s * 0.45)
          ..cubicTo(s * 0.75, -s * 1.05, s * 1.3, s * 0.05, 0, s * 0.95)
          ..close();
        canvas.drawPath(heart, _p..color = color);
      case 1:
        final leaf = Path()
          ..moveTo(0, -s)
          ..quadraticBezierTo(s * 1.05, 0, 0, s * 0.75)
          ..quadraticBezierTo(-s * 1.05, 0, 0, -s)
          ..close();
        canvas.drawPath(leaf, _p..color = color);
        canvas.drawLine(Offset(0, -s * 0.6), Offset(0, s), ink);
      case 2:
        canvas.drawOval(Rect.fromLTRB(-s * 0.6, -s * 0.35, s * 0.6, s), _p..color = color);
        canvas.drawArc(
          Rect.fromLTRB(-s * 0.75, -s * 0.75, s * 0.75, s * 0.15),
          math.pi,
          math.pi,
          true,
          _p..color = const Color(Tokens.colorPrebijenaInk),
        );
        canvas.drawLine(Offset(0, -s * 0.75), Offset(0, -s), ink);
      default:
        canvas.drawCircle(Offset.zero, s * 0.85, _p..color = color);
        canvas.drawCircle(Offset.zero, s * 0.5, ink);
    }
  }
}

/// Positions of the suit symbols for [value] in a box from −1 to 1, point-symmetric around the centre:
/// up to 3 in one column, then two columns with an odd one in the middle.
List<Offset> pipSpots(int value) {
  List<double> column(int n) => [for (var i = 0; i < n; i++) n == 1 ? 0.0 : -0.8 + 1.6 * i / (n - 1)];
  if (value <= 3) return [for (final y in column(value)) Offset(0, y)];
  final k = value ~/ 2;
  return [
    for (final y in column(k)) Offset(-0.6, y),
    for (final y in column(k)) Offset(0.6, y),
    if (value.isOdd) Offset.zero,
  ];
}
