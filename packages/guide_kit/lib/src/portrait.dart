import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// The guide's round portrait (NAPROTI_PLAN 8, 7.1): the pack-guides picture when there is one ([art]), else the
/// L0 drawing by code — five friendly animals with distinct silhouettes and colours (`design/tokens.json` →
/// `color.guide`).
class GuideAvatar extends StatelessWidget {
  const GuideAvatar({super.key, required this.guide, required this.size, this.art});

  final GuideId guide;
  final double size;

  /// The guide's still from pack-guides (`Skin.guidePortrait`), or null for L0.
  final ui.Image? art;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: GuidePortraitPainter(guide, art: art)),
  );
}

class GuidePortraitPainter extends CustomPainter {
  const GuidePortraitPainter(this.guide, {this.art});

  final GuideId guide;
  final ui.Image? art;

  static Color _c(int argb) => Color(argb);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    final circle = Rect.fromLTWH(0, 0, s, s);
    canvas.drawCircle(circle.center, s / 2, Paint()..color = _c(_bg(guide)));
    canvas.save();
    canvas.clipPath(Path()..addOval(circle.deflate(s * 0.03)));
    final img = art;
    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final side = math.min(src.width, src.height);
      final crop = Rect.fromLTWH((src.width - side) / 2, 0, side, side);
      canvas.drawImageRect(img, crop, circle, Paint()..filterQuality = FilterQuality.medium);
    } else {
      _Animal(canvas, s).draw(guide);
    }
    canvas.restore();
    canvas.drawCircle(
      circle.center,
      s / 2 - s * 0.015,
      Paint()
        ..color = _c(Tokens.colorGuideRing)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03,
    );
    canvas.restore();
  }

  static int _bg(GuideId g) => switch (g) {
    GuideId.sova => Tokens.colorGuideSovaBg,
    GuideId.lisak => Tokens.colorGuideLisakBg,
    GuideId.zajic => Tokens.colorGuideZajicBg,
    GuideId.bobr => Tokens.colorGuideBobrBg,
    GuideId.veverka => Tokens.colorGuideVeverkaBg,
  };

  @override
  bool shouldRepaint(GuidePortraitPainter old) => old.guide != guide || old.art != art;
}

/// L0 drawing of each animal in a unit square scaled to [s].
class _Animal {
  _Animal(this.canvas, this.s);

  final Canvas canvas;
  final double s;

  Offset p(double x, double y) => Offset(x * s, y * s);
  Paint fill(int argb) => Paint()..color = Color(argb);

  void oval(double x, double y, double rx, double ry, int argb) =>
      canvas.drawOval(Rect.fromCenter(center: p(x, y), width: rx * 2 * s, height: ry * 2 * s), fill(argb));

  void poly(List<Offset> pts, int argb) => canvas.drawPath(Path()..addPolygon(pts, true), fill(argb));

  void eyes(double y, double dx, double r, {double cx = 0.5}) {
    for (final x in [cx - dx, cx + dx]) {
      canvas.drawCircle(p(x, y), r * s, fill(Tokens.colorGuideNose));
      canvas.drawCircle(p(x + r * 0.35, y - r * 0.35), r * 0.35 * s, fill(Tokens.colorFigureEye));
    }
  }

  void draw(GuideId g) => switch (g) {
    GuideId.sova => _sova(),
    GuideId.lisak => _lisak(),
    GuideId.zajic => _zajic(),
    GuideId.bobr => _bobr(),
    GuideId.veverka => _veverka(),
  };

  /// Owl: round body, ear tufts, big face discs, beak.
  void _sova() {
    const c = Tokens.colorGuideSova, l = Tokens.colorGuideSovaLight;
    poly([p(.22, .4), p(.2, .14), p(.4, .3)], c);
    poly([p(.78, .4), p(.8, .14), p(.6, .3)], c);
    oval(.5, .6, .32, .34, c);
    oval(.5, .84, .17, .12, l);
    oval(.38, .5, .13, .13, l);
    oval(.62, .5, .13, .13, l);
    eyes(.5, .12, .06);
    poly([p(.45, .6), p(.55, .6), p(.5, .7)], Tokens.colorGuideBeak);
  }

  /// Fox: tall pointed ears, a pointed face with white cheeks.
  void _lisak() {
    const c = Tokens.colorGuideLisak, l = Tokens.colorGuideLisakLight;
    poly([p(.2, .44), p(.24, .1), p(.46, .32)], c);
    poly([p(.8, .44), p(.76, .1), p(.54, .32)], c);
    poly([p(.26, .38), p(.27, .2), p(.39, .32)], l);
    poly([p(.74, .38), p(.73, .2), p(.61, .32)], l);
    final head = Path()
      ..moveTo(.16 * s, .42 * s)
      ..quadraticBezierTo(.5 * s, .2 * s, .84 * s, .42 * s)
      ..quadraticBezierTo(.8 * s, .68 * s, .5 * s, .86 * s)
      ..quadraticBezierTo(.2 * s, .68 * s, .16 * s, .42 * s);
    canvas.drawPath(head, fill(c));
    for (final m in [1.0, -1.0]) {
      final x0 = .5 - .24 * m, x1 = .5 - .1 * m;
      final cheek = Path()
        ..moveTo(x0 * s, .56 * s)
        ..quadraticBezierTo(x1 * s, .58 * s, .5 * s, .86 * s)
        ..quadraticBezierTo((.5 - .2 * m) * s, .76 * s, x0 * s, .56 * s);
      canvas.drawPath(cheek, fill(l));
    }
    eyes(.5, .11, .04);
    oval(.5, .82, .045, .035, Tokens.colorGuideNose);
  }

  /// Hare: two long ears, a round head, a light muzzle.
  void _zajic() {
    const c = Tokens.colorGuideZajic, l = Tokens.colorGuideZajicLight;
    for (final m in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate((.5 + .13 * m) * s, .3 * s);
      canvas.rotate(m * 0.16);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .15 * s, height: .46 * s), fill(c));
      canvas.drawOval(Rect.fromCenter(center: Offset(0, .02 * s), width: .07 * s, height: .34 * s), fill(l));
      canvas.restore();
    }
    oval(.5, .64, .25, .22, c);
    oval(.5, .73, .11, .08, Tokens.colorGuideTooth);
    eyes(.6, .1, .04);
    poly([p(.47, .68), p(.53, .68), p(.5, .72)], l);
  }

  /// Beaver: small round ears, a wide head, two big front teeth.
  void _bobr() {
    const c = Tokens.colorGuideBobr, l = Tokens.colorGuideBobrLight;
    oval(.28, .36, .08, .08, c);
    oval(.72, .36, .08, .08, c);
    oval(.5, .6, .3, .27, c);
    oval(.5, .7, .16, .1, l);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(.44 * s, .72 * s, .56 * s, .84 * s), Radius.circular(.02 * s)),
      fill(Tokens.colorGuideTooth),
    );
    canvas.drawLine(p(.5, .72), p(.5, .84), fill(Tokens.colorGuideNose)..strokeWidth = .012 * s);
    oval(.5, .65, .06, .04, Tokens.colorGuideNose);
    eyes(.52, .11, .04);
  }

  /// Squirrel: a big bushy tail behind, tufted ears, a small face.
  void _veverka() {
    const c = Tokens.colorGuideVeverka, l = Tokens.colorGuideVeverkaLight;
    final tail = Path()
      ..moveTo(.6 * s, .95 * s)
      ..quadraticBezierTo(.98 * s, .8 * s, .9 * s, .4 * s)
      ..quadraticBezierTo(.84 * s, .12 * s, .62 * s, .18 * s)
      ..quadraticBezierTo(.8 * s, .3 * s, .72 * s, .55 * s)
      ..quadraticBezierTo(.66 * s, .75 * s, .6 * s, .95 * s);
    canvas.drawPath(tail, fill(c));
    oval(.86, .42, .04, .12, l);
    poly([p(.24, .48), p(.26, .2), p(.4, .4)], c);
    poly([p(.5, .4), p(.6, .2), p(.64, .48)], c);
    oval(.44, .62, .23, .22, c);
    oval(.44, .71, .12, .09, l);
    eyes(.58, .08, .035, cx: .44);
    oval(.44, .67, .03, .022, Tokens.colorGuideNose);
  }
}
