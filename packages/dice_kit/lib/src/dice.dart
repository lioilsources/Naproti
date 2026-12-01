import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';

/// Die types of NAPROTI_PLAN 10. The colour die has 6 faces in the colour order of the world.
enum DieType {
  d4(4),
  d6(6),
  d8(8),
  d10(10),
  d12(12),
  d20(20),
  color(6);

  const DieType(this.faces);

  final int faces;
}

/// Pip positions of a d6 face [value] in a unit square (−1..1).
List<Offset> pips(int value) {
  const c = Offset.zero, tl = Offset(-0.5, -0.5), tr = Offset(0.5, -0.5), bl = Offset(-0.5, 0.5);
  const br = Offset(0.5, 0.5), ml = Offset(-0.5, 0), mr = Offset(0.5, 0);
  return switch (value) {
    1 => const [c],
    2 => const [tl, br],
    3 => const [tl, c, br],
    4 => const [tl, tr, bl, br],
    5 => const [tl, tr, c, bl, br],
    6 => const [tl, tr, ml, mr, bl, br],
    _ => const [],
  };
}

/// One frame of a roll: the face shown, a spin and a hop. The rules decided [value] before the roll;
/// the animation only lands on it (10).
({int face, double angle, double lift}) rollFrame(DieType type, int value, double t, {required int seed}) {
  if (t >= 1) return (face: value, angle: 0, lift: 0);
  final k = t.clamp(0.0, 1.0);
  // Tumble: the face changes ever slower, the spin decays, two bounces.
  final step = (math.pow(k, 0.6) * 9).floor();
  final face = k > 0.85 ? value : 1 + ((seed * 7 + step * 13) % type.faces);
  final angle = (1 - k) * (1 - k) * 6 * (seed.isEven ? 1 : -1);
  final lift = (math.sin(math.pi * k * 2.5).abs()) * (1 - k);
  return (face: face, angle: angle, lift: lift);
}

/// Draws dice by code (L0) or from a pack sheet (L2: clip `roll` while rolling, `face_<n>` when it lands).
class DicePainter {
  DicePainter();

  final Paint _p = Paint()..isAntiAlias = true;
  final Map<String, TextPainter> _labels = {};

  /// A die of [side] centred on [c], turned by [angle], face [value]. [held] rings it in the held colour.
  void paint(
    Canvas canvas,
    Offset c,
    double side,
    DieType type,
    int value, {
    double angle = 0,
    bool held = false,
    SpriteSheet? sheet,
    int frame = -1,
  }) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final r = Rect.fromCenter(center: Offset.zero, width: side, height: side);
    if (sheet != null) {
      final img = frame >= 0 && sheet.animated ? sheet.page(frame) : sheet.still;
      final src = frame >= 0 && sheet.animated
          ? sheet.source(frame)
          : Rect.fromLTWH(0, 0, sheet.still.width.toDouble(), sheet.still.height.toDouble());
      canvas.drawImageRect(img, src, r, Paint()..filterQuality = FilterQuality.medium);
    } else if (type == DieType.d6) {
      _d6(canvas, r, value);
    } else {
      _polygon(canvas, r, type, value);
    }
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

  void _d6(Canvas canvas, Rect r, int value) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.2));
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorDiceBody));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorDiceEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.05,
    );
    final pip = Paint()..color = const Color(Tokens.colorDicePip);
    for (final p in pips(value)) {
      canvas.drawCircle(r.center + p * (r.width * 0.56), r.width * 0.095, pip);
    }
  }

  void _polygon(Canvas canvas, Rect r, DieType type, int value) {
    final n = switch (type) {
      DieType.d4 => 3,
      DieType.d8 => 4,
      DieType.d10 => 5,
      DieType.d12 => 5,
      DieType.d20 => 6,
      _ => 4,
    };
    final path = Path();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final p = r.center + Offset(math.cos(a), math.sin(a)) * (r.width * 0.55);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, _p..color = const Color(Tokens.colorDiceBody));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(Tokens.colorDiceEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.05,
    );
    final key = '$value@${r.width.round()}';
    final tp = _labels.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: '$value',
          style: TextStyle(
            color: const Color(Tokens.colorDicePip),
            fontSize: r.width * 0.42,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    // d4 reads at the top vertex (10); the others in the middle.
    final at = type == DieType.d4 ? r.center + Offset(0, -r.width * 0.12) : r.center;
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }
}
