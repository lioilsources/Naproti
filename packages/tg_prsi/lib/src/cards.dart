import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';

import 'rules.dart';

/// The hand as the owner sees it: by suit, then by rank (card ids already sort that way).
List<int> sortedHand(List<int> hand) => [...hand]..sort();

/// Where things lie on the table (specs/games/prsi.md, Naproti), in physical table coordinates:
/// hand strips at both edges (B on top), the draw pile, the discard pile and the suit in force in the middle.
class PrsiLayout {
  PrsiLayout(this.size, {required this.handShare, required this.pileShare, required this.cardAspect});

  final Size size;
  final double handShare, pileShare, cardAspect;

  double get _handH => size.height * handShare;

  /// The strip of the physical seat at the bottom (A) or the top (B).
  Rect strip({required bool top}) =>
      top ? Rect.fromLTWH(0, 0, size.width, _handH) : Rect.fromLTWH(0, size.height - _handH, size.width, _handH);

  Rect get middle => Rect.fromLTRB(0, _handH, size.width, size.height - _handH);

  Size get card {
    final h = math.min(middle.height * pileShare, size.width * 0.26 / cardAspect);
    return Size(h * cardAspect, h);
  }

  Rect get drawPile =>
      Rect.fromCenter(center: Offset(size.width * 0.3, middle.center.dy), width: card.width, height: card.height);
  Rect get discard =>
      Rect.fromCenter(center: Offset(size.width * 0.62, middle.center.dy), width: card.width, height: card.height);

  /// The suit in force (after a svršek it differs from the top card).
  Offset get suitCenter => Offset(size.width * 0.88, middle.center.dy);
  double get suitRadius => math.min(card.width * 0.3, size.width * 0.09);
}

/// Faces of the 32 Czech cards, drawn by code (L0): numbers 7–10 with as many suit symbols, spodek (symbol low),
/// svršek (symbol high), král (crown) and eso (one big symbol). No letters: figures are pictures.
class PrsiCardPainter {
  final Paint _p = Paint()..isAntiAlias = true;
  final Map<(int, int), TextPainter> _labels = {};
  final TilePainter _tiles = TilePainter();

  /// Pictures of the figure cards from the world pack, keyed by (team, rank): team = suit % 2, spodek the pawn,
  /// svršek the queen, král the king. A missing one is drawn by code.
  final Map<(int, int), ui.Image> pictures = {};

  static const _suits = [Tokens.colorPrsiSuit0, Tokens.colorPrsiSuit1, Tokens.colorPrsiSuit2, Tokens.colorPrsiSuit3];

  static Color suitColor(int suit) => Color(_suits[suit % 4]);

  void back(Canvas canvas, Rect r) => _tiles.back(canvas, r);

  void face(Canvas canvas, Rect r, int card) {
    final suit = suitOf(card), rank = rankOf(card);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.1));
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardFrame));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardFrameEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.03,
    );
    // Corner marks in two opposite corners: the number (7–10) and a small suit symbol.
    for (final turn in [0.0, math.pi]) {
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(turn);
      final corner = Offset(-r.width / 2 + r.width * 0.08, -r.height / 2 + r.height * 0.04);
      var y = corner.dy;
      if (rank <= 3) {
        final label = _label(rank + 7, suit, (r.height * 0.15).round());
        label.paint(canvas, Offset(corner.dx, y));
        y += label.height;
      }
      canvas.save();
      canvas.translate(corner.dx + r.width * 0.08, y + r.width * 0.09);
      pip(canvas, r.width * 0.16, suit);
      canvas.restore();
      canvas.restore();
    }
    final inner = Rect.fromCenter(center: r.center, width: r.width * 0.56, height: r.height * 0.62);
    if (rank <= 3) {
      final spots = pipSpots(rank + 7);
      final size = math.min(inner.width * 0.36, inner.height / 5 * 0.62 * 1.3);
      for (final s in spots) {
        canvas.save();
        canvas.translate(inner.center.dx + s.dx * inner.width / 2, inner.center.dy + s.dy * inner.height / 2);
        if (s.dy > 0) canvas.rotate(math.pi);
        pip(canvas, size, suit);
        canvas.restore();
      }
    } else if (rank == prsiAce) {
      canvas.save();
      canvas.translate(inner.center.dx, inner.center.dy);
      canvas.drawCircle(
        Offset.zero,
        inner.width * 0.55,
        Paint()
          ..color = suitColor(suit)
          ..style = PaintingStyle.stroke
          ..strokeWidth = inner.width * 0.05,
      );
      pip(canvas, inner.width * 0.75, suit);
      canvas.restore();
    } else {
      _figure(canvas, inner, suit, rank);
    }
  }

  /// A simple person: spodek holds the symbol low, svršek high, král wears a crown.
  void _figure(Canvas canvas, Rect r, int suit, int rank) {
    final u = r.width;
    final c = r.center;
    final art = pictures[(suit % 2, rank)];
    if (art != null) {
      // The character's portrait, the suit symbol low (spodek) or high (svršek, král) on a frame-coloured disc.
      final frame = RRect.fromRectAndRadius(r.inflate(u * 0.12), Radius.circular(u * 0.08));
      canvas.save();
      canvas.clipRRect(frame);
      paintCover(canvas, art, frame.outerRect, keepTop: true);
      canvas.restore();
      canvas.drawRRect(
        frame,
        Paint()
          ..color = suitColor(suit)
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.05,
      );
      final at = rank == 4 ? Offset(c.dx, frame.bottom - u * 0.2) : Offset(c.dx, frame.top + u * 0.2);
      canvas.drawCircle(at, u * 0.19, _p..color = const Color(Tokens.colorCardFrame));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      pip(canvas, u * 0.26, suit);
      canvas.restore();
      return;
    }
    final ink = Paint()
      ..color = const Color(Tokens.colorPrsiInk)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.04;
    final body = Path()
      ..moveTo(c.dx - u * 0.18, c.dy - u * 0.02)
      ..lineTo(c.dx + u * 0.18, c.dy - u * 0.02)
      ..lineTo(c.dx + u * 0.34, c.dy + u * 0.62)
      ..lineTo(c.dx - u * 0.34, c.dy + u * 0.62)
      ..close();
    canvas.drawPath(body, _p..color = suitColor(suit));
    canvas.drawPath(body, ink);
    final head = Offset(c.dx, c.dy - u * 0.2);
    canvas.drawCircle(head, u * 0.17, _p..color = const Color(Tokens.colorPrsiFigure));
    canvas.drawCircle(head, u * 0.17, ink);
    canvas.drawCircle(head + Offset(-u * 0.06, -u * 0.02), u * 0.025, _p..color = const Color(Tokens.colorPrsiInk));
    canvas.drawCircle(head + Offset(u * 0.06, -u * 0.02), u * 0.025, _p..color = const Color(Tokens.colorPrsiInk));
    final symbolAt = switch (rank) {
      prsiQueen => Offset(c.dx, r.top + u * 0.12),
      4 => Offset(c.dx, c.dy + u * 0.36),
      _ => Offset(c.dx, c.dy + u * 0.24),
    };
    if (rank == 6) {
      final crown = Path()
        ..addPolygon([
          head + Offset(-u * 0.17, -u * 0.12),
          head + Offset(-u * 0.2, -u * 0.38),
          head + Offset(-u * 0.07, -u * 0.24),
          head + Offset(0, -u * 0.42),
          head + Offset(u * 0.07, -u * 0.24),
          head + Offset(u * 0.2, -u * 0.38),
          head + Offset(u * 0.17, -u * 0.12),
        ], true);
      canvas.drawPath(crown, _p..color = const Color(Tokens.colorUiAccent));
      canvas.drawPath(crown, ink);
    }
    canvas.save();
    canvas.translate(symbolAt.dx, symbolAt.dy);
    if (rank != prsiQueen) {
      canvas.drawCircle(Offset.zero, u * 0.17, _p..color = const Color(Tokens.colorCardFrame));
    }
    pip(canvas, u * 0.26, suit);
    canvas.restore();
  }

  TextPainter _label(int value, int suit, int px) => _labels.putIfAbsent(
    (value * 4 + suit, px),
    () => TextPainter(
      text: TextSpan(
        text: '$value',
        style: TextStyle(color: suitColor(suit), fontSize: px.toDouble(), fontWeight: FontWeight.w800, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  /// One suit symbol of [size] centred on the origin: 0 heart (červené), 1 leaf (zelené), 2 ball (kule),
  /// 3 acorn (žaludy).
  void pip(Canvas canvas, double size, int suit) {
    final s = size / 2;
    final color = suitColor(suit);
    final ink = Paint()
      ..color = const Color(Tokens.colorPrsiInk)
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
        canvas.drawCircle(Offset.zero, s * 0.85, _p..color = color);
        canvas.drawCircle(Offset.zero, s * 0.5, ink);
      default:
        canvas.drawOval(Rect.fromLTRB(-s * 0.6, -s * 0.35, s * 0.6, s), _p..color = color);
        canvas.drawArc(
          Rect.fromLTRB(-s * 0.75, -s * 0.75, s * 0.75, s * 0.15),
          math.pi,
          math.pi,
          true,
          _p..color = const Color(Tokens.colorPrsiInk),
        );
        canvas.drawLine(Offset(0, -s * 0.75), Offset(0, -s), ink);
    }
  }
}

/// Positions of the suit symbols for [value] (7–10) in a box from −1 to 1, point-symmetric around the centre:
/// two columns, the odd one in the middle.
List<Offset> pipSpots(int value) {
  List<double> column(int n) => [for (var i = 0; i < n; i++) n == 1 ? 0.0 : -0.8 + 1.6 * i / (n - 1)];
  final k = value ~/ 2;
  return [
    for (final y in column(k)) Offset(-0.6, y),
    for (final y in column(k)) Offset(0.6, y),
    if (value.isOdd) Offset.zero,
  ];
}
