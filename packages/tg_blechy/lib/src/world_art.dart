import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';

/// Fills [rect] (or [rrect] / [path] when given) with the world texture [img], tiled [tileDp] per image side.
void paintTexture(
  Canvas canvas,
  ui.Image img,
  Rect rect, {
  required double tileDp,
  RRect? rrect,
  Path? path,
  double opacity = 1,
}) {
  final s = tileDp / img.width;
  final m = Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, rect.left, rect.top, 0, 1]);
  final paint = Paint()
    ..shader = ImageShader(img, TileMode.repeated, TileMode.repeated, m, filterQuality: FilterQuality.medium)
    ..color = Color.fromRGBO(0, 0, 0, opacity);
  if (path != null) {
    canvas.drawPath(path, paint);
  } else if (rrect != null) {
    canvas.drawRRect(rrect, paint);
  } else {
    canvas.drawRect(rect, paint);
  }
}

/// Draws the whole of [img] stretched into [dst] (props: balls, stones, pins).
void paintProp(Canvas canvas, ui.Image img, Rect dst, {double opacity = 1}) {
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    dst,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, opacity),
  );
}

/// Draws the still of a world figure [sheet] with its feet at [feet], [height] tall, turned by [angle]
/// (0 faces seat A, pi faces seat B).
void paintFigure(Canvas canvas, SpriteSheet sheet, Offset feet, double height, {double angle = 0, double opacity = 1}) {
  final img = sheet.still;
  final w = height * img.width / img.height;
  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  if (angle != 0) canvas.rotate(angle);
  paintProp(canvas, img, Rect.fromLTWH(-w * sheet.pivot.dx, -height * sheet.pivot.dy, w, height), opacity: opacity);
  canvas.restore();
}

/// The figure still fitted into [box] (feet at its bottom centre), turned about the box centre by [angle].
void paintFigureIn(Canvas canvas, SpriteSheet sheet, Rect box, {double angle = 0, double opacity = 1}) {
  final img = sheet.still;
  final h = math.min(box.height, box.width * img.height / img.width);
  canvas.save();
  canvas.translate(box.center.dx, box.center.dy);
  if (angle != 0) canvas.rotate(angle);
  paintFigure(canvas, sheet, Offset(0, h / 2), h, opacity: opacity);
  canvas.restore();
}
