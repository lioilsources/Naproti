import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// A paint that tiles a world texture (`board.*` slot, specs/pack.md) every [tile] logical pixels.
Paint texturePaint(ui.Image img, double tile) {
  final k = tile / math.max(1, img.width);
  return Paint()
    ..filterQuality = FilterQuality.medium
    ..shader = ui.ImageShader(
      img,
      TileMode.repeated,
      TileMode.repeated,
      Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    );
}

/// Draws [img] into [dst] keeping its aspect: cropped to fill, from the top when it is taller (heads stay in).
void paintCover(Canvas canvas, ui.Image img, Rect dst, {double opacity = 1}) {
  final w = img.width.toDouble(), h = img.height.toDouble();
  final k = math.max(dst.width / w, dst.height / h);
  final sw = dst.width / k, sh = dst.height / k;
  final src = Rect.fromLTWH((w - sw) / 2, h > w ? 0 : (h - sh) / 2, sw, sh);
  canvas.drawImageRect(
    img,
    src,
    dst,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0)),
  );
}

/// Draws [img] cover-cropped into the circle at [c] with radius [r].
void paintRound(Canvas canvas, ui.Image img, Offset c, double r, {double opacity = 1}) {
  canvas.save();
  canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
  paintCover(
    canvas,
    img,
    Rect.fromCircle(center: c, radius: r),
    opacity: opacity,
  );
  canvas.restore();
}

/// The portrait of the team that plays a seat (its king, from the world pack), shown in the seat's apron.
class SeatPortrait extends StatelessWidget {
  const SeatPortrait({super.key, required this.image, required this.team, required this.size});

  final ui.Image image;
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
