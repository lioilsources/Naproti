import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

// Painting helpers for world art from a pack (specs/pack.md). Games draw these over their L0 shapes
// and keep L0 when a slot's image is null. Angles are radians: 0 faces seat A, pi faces seat B.

/// The paint colour that only carries [opacity] (image draws use the paint's alpha).
Color _alpha(double opacity) => Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0));

Paint _imagePaint(double opacity) => Paint()
  ..filterQuality = FilterQuality.medium
  ..color = _alpha(opacity);

/// A paint that tiles the world texture [img] (`board.*` slot) every [tile] logical pixels,
/// with the tile grid anchored at [origin].
Paint texturePaint(ui.Image img, double tile, {Offset origin = Offset.zero, double opacity = 1}) {
  final k = tile / math.max(1, img.width);
  return Paint()
    ..filterQuality = FilterQuality.medium
    ..color = _alpha(opacity)
    ..shader = ui.ImageShader(
      img,
      TileMode.repeated,
      TileMode.repeated,
      Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, origin.dx, origin.dy, 0, 1]),
      filterQuality: FilterQuality.medium,
    );
}

/// Fills [rect] (or [rrect] / [path] when given) with the texture [img], one image per [tile] px,
/// tiles anchored at the top left of [rect]. Without [tile] a tile is half the shorter side of [rect].
void paintTexture(
  Canvas canvas,
  ui.Image img,
  Rect rect, {
  double? tile,
  RRect? rrect,
  Path? path,
  double opacity = 1,
}) {
  final paint = texturePaint(img, tile ?? rect.shortestSide / 2, origin: rect.topLeft, opacity: opacity);
  if (path != null) {
    canvas.drawPath(path, paint);
  } else if (rrect != null) {
    canvas.drawRRect(rrect, paint);
  } else {
    canvas.drawRect(rect, paint);
  }
}

/// The part of an [iw] x [ih] image that covers a [dst] box keeping the aspect (centre crop).
/// With [keepTop] an image taller than wide is cropped from its top, so heads stay in.
Rect coverSource(double iw, double ih, Size dst, {bool keepTop = false}) {
  final k = math.max(dst.width / iw, dst.height / ih);
  final sw = dst.width / k, sh = dst.height / k;
  return Rect.fromLTWH((iw - sw) / 2, keepTop && ih > iw ? 0 : (ih - sh) / 2, sw, sh);
}

/// Draws [img] into [dst] keeping its aspect, cropped to fill it (cover); see [coverSource] for [keepTop].
void paintCover(Canvas canvas, ui.Image img, Rect dst, {double opacity = 1, bool keepTop = false}) {
  final src = coverSource(img.width.toDouble(), img.height.toDouble(), dst.size, keepTop: keepTop);
  canvas.drawImageRect(img, src, dst, _imagePaint(opacity));
}

/// Draws the whole of [img] stretched into [dst] (props: balls, stones, pins).
void paintProp(Canvas canvas, ui.Image img, Rect dst, {double opacity = 1}) {
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  canvas.drawImageRect(img, src, dst, _imagePaint(opacity));
}

/// Draws the whole of [img] in the square around the circle at [c] with radius [r], unclipped
/// (props seen from above with a transparent background: puck, ball, marble).
void paintDisc(Canvas canvas, ui.Image img, Offset c, double r, {double opacity = 1}) =>
    paintProp(canvas, img, Rect.fromCircle(center: c, radius: r), opacity: opacity);

/// Draws [img] cover-cropped (top kept on tall images: the face) and clipped to the circle at [c] with radius [r].
void paintRound(Canvas canvas, ui.Image img, Offset c, double r, {double opacity = 1}) {
  final dst = Rect.fromCircle(center: c, radius: r);
  canvas.save();
  canvas.clipPath(Path()..addOval(dst));
  paintCover(canvas, img, dst, opacity: opacity, keepTop: true);
  canvas.restore();
}

/// Draws the still of a world figure [sheet] with its feet at [feet], [height] px tall, turned by [angle].
/// With [shadow] a soft oval shadow lies under the feet.
void paintFigure(
  Canvas canvas,
  SpriteSheet sheet,
  Offset feet,
  double height, {
  double angle = 0,
  double opacity = 1,
  bool shadow = false,
}) {
  final img = sheet.still;
  final w = height * img.width / img.height;
  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  if (angle != 0) canvas.rotate(angle);
  if (shadow) {
    final c = const Color(Tokens.colorFigureShadow);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.62, height: height * 0.16),
      Paint()..color = opacity >= 1 ? c : c.withValues(alpha: c.a * opacity.clamp(0.0, 1.0)),
    );
  }
  paintProp(canvas, img, Rect.fromLTWH(-w * sheet.pivot.dx, -height * sheet.pivot.dy, w, height), opacity: opacity);
  canvas.restore();
}

/// The figure height that fits an [iw] x [ih] still into [box] keeping its aspect.
double figureFitHeight(double iw, double ih, Rect box) => math.min(box.height, box.width * ih / iw);

/// The figure still fitted into [box] (feet at the bottom centre of the fitted still), turned about the box centre by [angle].
void paintFigureIn(Canvas canvas, SpriteSheet sheet, Rect box, {double angle = 0, double opacity = 1, bool shadow = false}) {
  final img = sheet.still;
  final h = figureFitHeight(img.width.toDouble(), img.height.toDouble(), box);
  canvas.save();
  canvas.translate(box.center.dx, box.center.dy);
  if (angle != 0) canvas.rotate(angle);
  paintFigure(canvas, sheet, Offset(0, h / 2), h, opacity: opacity, shadow: shadow);
  canvas.restore();
}

/// The portrait of the team that plays a seat (its king, from the world pack), shown in the seat's apron:
/// [image] in a team-coloured disc with a dark team ring.
class SeatPortrait extends StatelessWidget {
  const SeatPortrait({super.key, required this.image, required this.team, required this.size});

  final ui.Image image;

  /// 0 for team A, otherwise team B.
  final int team;
  final double size;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _SeatPortraitPainter(image, team)),
    ),
  );
}

class _SeatPortraitPainter extends CustomPainter {
  const _SeatPortraitPainter(this.image, this.team);

  final ui.Image image;
  final int team;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, r, Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB));
    paintRound(canvas, image, c, r * 0.9);
    canvas.drawCircle(
      c,
      r * 0.95,
      Paint()
        ..color = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.1,
    );
  }

  @override
  bool shouldRepaint(_SeatPortraitPainter old) => old.image != image || old.team != team;
}
