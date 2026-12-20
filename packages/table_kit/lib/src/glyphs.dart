import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// Icons drawn by code, so the table needs no reading and no icon font (NAPROTI_PLAN 1).
enum Glyph {
  pause,
  play,
  undo,
  hint,
  flag,
  replay,
  shelf,
  yes,
  no,
  peek,
  fair,
  talk,
  download,
  plus,
  back,
  robot,
  guest,
  star,
  cup,
  lock,
  bag,
  help,
}

class GlyphPainter extends CustomPainter {
  const GlyphPainter(this.glyph, this.color);

  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    Offset p(double x, double y) => Offset(x * s, y * s);
    switch (glyph) {
      case Glyph.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.25 * s, .2 * s, .42 * s, .8 * s), Radius.circular(s * .05)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.58 * s, .2 * s, .75 * s, .8 * s), Radius.circular(s * .05)),
          fill,
        );
      case Glyph.play:
        canvas.drawPath(Path()..addPolygon([p(.3, .18), p(.82, .5), p(.3, .82)], true), fill);
      case Glyph.undo:
        canvas.drawArc(Rect.fromCircle(center: p(.55, .55), radius: .27 * s), math.pi, math.pi * 1.4, false, stroke);
        canvas.drawPath(Path()..addPolygon([p(.12, .52), p(.28, .3), p(.4, .58)], true), fill);
      case Glyph.hint:
        canvas.drawCircle(p(.5, .42), .2 * s, fill);
        canvas.drawLine(p(.42, .7), p(.58, .7), stroke);
        canvas.drawLine(p(.45, .84), p(.55, .84), stroke);
        for (var i = 0; i < 5; i++) {
          final a = math.pi * (1.0 + i / 4);
          canvas.drawLine(
            p(.5 + .3 * math.cos(a), .42 + .3 * math.sin(a)),
            p(.5 + .38 * math.cos(a), .42 + .38 * math.sin(a)),
            stroke,
          );
        }
      case Glyph.flag:
        canvas.drawLine(p(.3, .15), p(.3, .88), stroke);
        canvas.drawPath(Path()..addPolygon([p(.3, .17), p(.8, .32), p(.3, .5)], true), fill);
      case Glyph.replay:
        canvas.drawArc(Rect.fromCircle(center: p(.5, .5), radius: .3 * s), -math.pi * .3, math.pi * 1.6, false, stroke);
        canvas.drawPath(Path()..addPolygon([p(.66, .1), p(.86, .3), p(.6, .36)], true), fill);
      case Glyph.shelf:
        for (final (x, y) in [(.2, .2), (.55, .2), (.2, .55), (.55, .55)]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x * s, y * s, .25 * s, .25 * s), Radius.circular(s * .05)),
            fill,
          );
        }
      case Glyph.yes:
        canvas.drawPath(Path()..addPolygon([p(.2, .52), p(.42, .74), p(.82, .28)], false), stroke);
      case Glyph.no:
        canvas.drawLine(p(.25, .25), p(.75, .75), stroke);
        canvas.drawLine(p(.75, .25), p(.25, .75), stroke);
      case Glyph.peek:
        // An eye: hold a finger here to look (4.4).
        canvas.drawPath(
          Path()
            ..moveTo(.1 * s, .5 * s)
            ..quadraticBezierTo(.5 * s, .1 * s, .9 * s, .5 * s)
            ..quadraticBezierTo(.5 * s, .9 * s, .1 * s, .5 * s)
            ..close(),
          stroke,
        );
        canvas.drawCircle(p(.5, .5), .13 * s, fill);
      case Glyph.fair:
        // Scales: "Fér hra" (8.4).
        canvas.drawLine(p(.5, .15), p(.5, .82), stroke);
        canvas.drawLine(p(.3, .82), p(.7, .82), stroke);
        canvas.drawLine(p(.15, .3), p(.85, .3), stroke);
        for (final x in [.22, .78]) {
          canvas.drawArc(Rect.fromCenter(center: p(x, .5), width: .3 * s, height: .26 * s), 0, math.pi, true, fill);
        }
      case Glyph.talk:
        // A speech bubble: the guide's comments (8.3).
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.15 * s, .2 * s, .85 * s, .66 * s), Radius.circular(s * .14)),
          fill,
        );
        canvas.drawPath(Path()..addPolygon([p(.3, .6), p(.5, .62), p(.26, .84)], true), fill);
      case Glyph.download:
        // An arrow into a tray: fetch a world pack (specs/pack.md, Stahování).
        canvas.drawLine(p(.5, .14), p(.5, .58), stroke);
        canvas.drawPath(Path()..addPolygon([p(.3, .46), p(.7, .46), p(.5, .7)], true), fill);
        canvas.drawPath(Path()..addPolygon([p(.18, .66), p(.18, .84), p(.82, .84), p(.82, .66)], false), stroke);
      case Glyph.plus:
        // Add a player (specs/meta.md, Profily).
        canvas.drawLine(p(.5, .18), p(.5, .82), stroke);
        canvas.drawLine(p(.18, .5), p(.82, .5), stroke);
      case Glyph.back:
        canvas.drawLine(p(.8, .5), p(.24, .5), stroke);
        canvas.drawPath(Path()..addPolygon([p(.2, .5), p(.46, .26), p(.46, .74)], true), fill);
      case Glyph.robot:
        // The guide (AI) as the other player: a round head with an antenna.
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.2 * s, .32 * s, .8 * s, .82 * s), Radius.circular(s * .14)),
          stroke,
        );
        canvas.drawLine(p(.5, .32), p(.5, .16), stroke);
        canvas.drawCircle(p(.5, .13), .06 * s, fill);
        canvas.drawCircle(p(.38, .54), .07 * s, fill);
        canvas.drawCircle(p(.62, .54), .07 * s, fill);
      case Glyph.star:
        // A sticker in the album (specs/meta.md, Album).
        final star = Path();
        for (var i = 0; i < 10; i++) {
          final r = (i.isEven ? .42 : .18) * s;
          final a = -math.pi / 2 + i * math.pi / 5;
          final pt = Offset(.5 * s + r * math.cos(a), .54 * s + r * math.sin(a));
          if (i == 0) {
            star.moveTo(pt.dx, pt.dy);
          } else {
            star.lineTo(pt.dx, pt.dy);
          }
        }
        canvas.drawPath(star..close(), fill);
      case Glyph.cup:
        // The tournament and its ceremony (specs/meta.md, Turnaj).
        canvas.drawPath(
          Path()
            ..moveTo(.24 * s, .16 * s)
            ..lineTo(.76 * s, .16 * s)
            ..quadraticBezierTo(.76 * s, .58 * s, .5 * s, .6 * s)
            ..quadraticBezierTo(.24 * s, .58 * s, .24 * s, .16 * s)
            ..close(),
          fill,
        );
        canvas.drawArc(Rect.fromLTRB(.1 * s, .2 * s, .34 * s, .44 * s), math.pi / 2, math.pi, false, stroke);
        canvas.drawArc(Rect.fromLTRB(.66 * s, .2 * s, .9 * s, .44 * s), -math.pi / 2, math.pi, false, stroke);
        canvas.drawLine(p(.5, .6), p(.5, .78), stroke);
        canvas.drawLine(p(.3, .84), p(.7, .84), stroke);
      case Glyph.lock:
        // Not in the free part (specs/meta.md, Odemčení).
        canvas.drawArc(Rect.fromLTRB(.3 * s, .14 * s, .7 * s, .58 * s), math.pi, math.pi, false, stroke);
        canvas.drawLine(p(.3, .36), p(.3, .46), stroke);
        canvas.drawLine(p(.7, .36), p(.7, .46), stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.2 * s, .44 * s, .8 * s, .88 * s), Radius.circular(s * .08)),
          fill,
        );
      case Glyph.bag:
        // The shop (specs/meta.md, Odemčení): a shopping bag with two handles.
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(.18 * s, .36 * s, .82 * s, .88 * s), Radius.circular(s * .08)),
          fill,
        );
        canvas.drawArc(Rect.fromLTRB(.34 * s, .12 * s, .66 * s, .56 * s), math.pi, math.pi, false, stroke);
      case Glyph.help:
        // A question mark: the rules and the lesson (specs/meta.md, Pravidla a lekce).
        canvas.drawPath(
          Path()
            ..moveTo(.32 * s, .36 * s)
            ..cubicTo(.32 * s, .08 * s, .7 * s, .1 * s, .7 * s, .35 * s)
            ..cubicTo(.7 * s, .5 * s, .5 * s, .5 * s, .5 * s, .66 * s),
          stroke,
        );
        canvas.drawCircle(p(.5, .85), .07 * s, fill);
      case Glyph.guest:
        // A person without a profile.
        canvas.drawCircle(p(.5, .32), .16 * s, stroke);
        canvas.drawArc(Rect.fromLTRB(.18 * s, .56 * s, .82 * s, 1.1 * s), math.pi, math.pi, false, stroke);
    }
  }

  @override
  bool shouldRepaint(GlyphPainter old) => old.glyph != glyph || old.color != color;
}

/// A round button with a glyph, at least `table.button_dp` (4.1). [onTap] null = disabled.
class GlyphButton extends StatelessWidget {
  const GlyphButton({super.key, required this.glyph, required this.size, this.onTap, this.strong = false, this.badge});

  final Glyph glyph;
  final double size;
  final VoidCallback? onTap;
  final bool strong;

  /// Small number in the corner (hints left).
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = Color(enabled ? (strong ? Tokens.colorUiBackground : Tokens.colorUiText) : Tokens.colorUiDisabled);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(strong && enabled ? Tokens.colorUiButtonStrong : Tokens.colorUiButton),
                ),
                child: Padding(
                  padding: EdgeInsets.all(size * 0.22),
                  child: CustomPaint(painter: GlyphPainter(glyph, fg)),
                ),
              ),
            ),
            if (badge != null)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: size * 0.36,
                  height: size * 0.36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(Tokens.colorUiAccent)),
                  child: Text(
                    '$badge',
                    style: TextStyle(
                      color: const Color(Tokens.colorUiBackground),
                      fontSize: size * 0.22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
