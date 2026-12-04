import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';

// World art from the pack (specs/pack.md) drawn over the code's L0 shapes; callers keep L0 when an image is null.

final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

/// Fills [shape] with the board texture [img] repeated in tiles of [tile] px (default: half the shorter side).
void paintTexture(Canvas canvas, ui.Image img, RRect shape, {double? tile}) {
  final t = tile ?? shape.outerRect.shortestSide / 2;
  final s = t / img.width;
  final m = Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, shape.left, shape.top, 0, 1]);
  canvas.drawRRect(
    shape,
    Paint()..shader = ui.ImageShader(img, TileMode.repeated, TileMode.repeated, m, filterQuality: FilterQuality.medium),
  );
}

/// Draws [img] into [dst], cropped to keep its aspect (cover).
void paintCover(Canvas canvas, ui.Image img, Rect dst) {
  final iw = img.width.toDouble(), ih = img.height.toDouble();
  final k = math.max(dst.width / iw, dst.height / ih);
  final sw = dst.width / k, sh = dst.height / k;
  canvas.drawImageRect(img, Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh), dst, _paint);
}

/// Draws the whole of [img] in a circle of radius [r] around [c] (props seen from above: puck, ball, marble).
void paintDisc(Canvas canvas, ui.Image img, Offset c, double r) {
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  canvas.drawImageRect(img, src, Rect.fromCircle(center: c, radius: r), _paint);
}

/// A portrait still cut to a circle of radius [r] around [c] (upper square: the face).
void paintPortrait(Canvas canvas, ui.Image img, Offset c, double r) {
  final iw = img.width.toDouble(), ih = img.height.toDouble();
  final side = math.min(iw, ih);
  final dst = Rect.fromCircle(center: c, radius: r);
  canvas.save();
  canvas.clipPath(Path()..addOval(dst));
  canvas.drawImageRect(img, Rect.fromLTWH((iw - side) / 2, 0, side, side), dst, _paint);
  canvas.restore();
}

/// The still of a figure standing with its feet at [feet], [height] px tall, turned by [facing]
/// (0 faces seat A, pi faces seat B), with a soft shadow under the feet.
void paintFigure(Canvas canvas, SpriteSheet sheet, Offset feet, double height, {double facing = 0}) {
  final img = sheet.still;
  final w = height * img.width / img.height;
  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  if (facing != 0) canvas.rotate(facing);
  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: w * 0.62, height: height * 0.16),
    Paint()..color = const Color(Tokens.colorFigureShadow),
  );
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    Rect.fromLTWH(-w * sheet.pivot.dx, -height * sheet.pivot.dy, w, height),
    _paint,
  );
  canvas.restore();
}
