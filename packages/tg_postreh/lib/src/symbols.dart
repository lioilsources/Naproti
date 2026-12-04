import 'dart:math' as math;
import 'dart:ui';

import 'package:shared_gen/shared_gen.dart';

/// The shared symbol set of Postřeh (specs/games/postreh.md "Sloty"): 31 simple pictures drawn by code in a unit box
/// [-1, 1]², each with its own shape and colour, outlined in ink so they read at phone size. Orders above 5 reuse
/// the set with the colours turned (placeholder).
const postrehSymbolCount = 31;

const _y = Color(Tokens.colorPostrehYellow);
const _o = Color(Tokens.colorPostrehOrange);
const _r = Color(Tokens.colorPostrehRed);
const _p = Color(Tokens.colorPostrehPink);
const _v = Color(Tokens.colorPostrehPurple);
const _b = Color(Tokens.colorPostrehBlue);
const _c = Color(Tokens.colorPostrehCyan);
const _g = Color(Tokens.colorPostrehGreen);
const _n = Color(Tokens.colorPostrehBrown);
const _w = Color(Tokens.colorPostrehWhite);
const _ink = Color(Tokens.colorPostrehInk);

/// Draws symbol [id] centred at [at] with radius [r], turned by [deg] degrees.
void paintSymbol(Canvas canvas, int id, Offset at, double r, double deg) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(deg * math.pi / 180);
  canvas.scale(r);
  _Pen(canvas, id >= postrehSymbolCount).draw(id % postrehSymbolCount);
  canvas.restore();
}

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

List<Offset> _ring(int n, double rad, {double turn = -math.pi / 2, double inner = 0}) => [
  for (var i = 0; i < n * (inner > 0 ? 2 : 1); i++)
    Offset.fromDirection(turn + i * math.pi * 2 / (n * (inner > 0 ? 2 : 1)), inner > 0 && i.isOdd ? inner : rad),
];

class _Pen {
  _Pen(this.c, this.alt);

  final Canvas c;
  final bool alt;

  Color _col(Color k) => alt ? Color.lerp(k, _ink, 0.35)! : k;

  void fill(Path p, Color k) {
    c.drawPath(p, Paint()..color = _col(k));
    c.drawPath(
      p,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.08
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void line(Offset a, Offset b, Color k, [double w = 0.16]) => c.drawLine(
    a,
    b,
    Paint()
      ..color = _col(k)
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round,
  );

  Path circle(double x, double y, double r) => Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
  Path rect(double l, double t, double r, double b) => Path()..addRect(Rect.fromLTRB(l, t, r, b));

  void draw(int id) {
    switch (id) {
      case 0: // sun
        for (final d in _ring(8, 1)) {
          line(d * 0.55, d * 0.92, _o, 0.14);
        }
        fill(circle(0, 0, 0.5), _y);
      case 1: // moon
        fill(Path.combine(PathOperation.difference, circle(0, 0, 0.85), circle(0.38, -0.2, 0.7)), _y);
      case 2: // star
        fill(_poly(_ring(5, 0.95, inner: 0.42)), _y);
      case 3: // heart
        fill(
          Path()
            ..moveTo(0, 0.85)
            ..cubicTo(-1.1, 0.05, -0.75, -0.95, 0, -0.4)
            ..cubicTo(0.75, -0.95, 1.1, 0.05, 0, 0.85),
          _r,
        );
      case 4: // drop
        fill(
          Path()
            ..moveTo(0, -0.95)
            ..quadraticBezierTo(0.7, 0, 0.6, 0.35)
            ..arcToPoint(const Offset(-0.6, 0.35), radius: const Radius.circular(0.62))
            ..quadraticBezierTo(-0.7, 0, 0, -0.95),
          _b,
        );
      case 5: // leaf
        fill(
          Path()
            ..moveTo(-0.8, 0.8)
            ..quadraticBezierTo(-0.9, -0.8, 0.85, -0.85)
            ..quadraticBezierTo(0.8, 0.9, -0.8, 0.8),
          _g,
        );
        line(const Offset(-0.75, 0.75), const Offset(0.4, -0.4), _ink, 0.07);
      case 6: // flower
        for (final d in _ring(5, 0.55)) {
          fill(circle(d.dx, d.dy, 0.38), _p);
        }
        fill(circle(0, 0, 0.3), _y);
      case 7: // cloud
        fill(
          Path.combine(
            PathOperation.union,
            Path.combine(PathOperation.union, circle(-0.45, 0.1, 0.4), circle(0.1, -0.2, 0.55)),
            Path.combine(PathOperation.union, circle(0.55, 0.15, 0.38), rect(-0.45, 0.1, 0.55, 0.5)),
          ),
          _w,
        );
      case 8: // lightning
        fill(
          _poly(const [
            Offset(0.2, -1),
            Offset(-0.6, 0.15),
            Offset(-0.05, 0.15),
            Offset(-0.3, 1),
            Offset(0.6, -0.25),
            Offset(0.05, -0.25),
          ]),
          _o,
        );
      case 9: // fish
        fill(_poly(const [Offset(0.35, 0), Offset(0.95, -0.5), Offset(0.95, 0.5)]), _o);
        fill(Path()..addOval(Rect.fromLTRB(-0.95, -0.5, 0.55, 0.5)), _o);
        c.drawCircle(const Offset(-0.5, -0.1), 0.1, Paint()..color = _ink);
      case 10: // apple
        fill(Path.combine(PathOperation.union, circle(-0.3, 0.15, 0.6), circle(0.3, 0.15, 0.6)), _r);
        line(const Offset(0, -0.4), const Offset(0.1, -0.85), _n, 0.12);
        fill(Path()..addOval(Rect.fromLTRB(0.15, -0.95, 0.65, -0.6)), _g);
      case 11: // house
        fill(rect(-0.65, -0.1, 0.65, 0.85), _n);
        fill(_poly(const [Offset(-0.95, 0), Offset(0, -0.9), Offset(0.95, 0)]), _r);
        fill(rect(-0.18, 0.35, 0.18, 0.85), _y);
      case 12: // tree
        fill(rect(-0.15, 0.4, 0.15, 0.95), _n);
        fill(_poly(const [Offset(-0.8, 0.5), Offset(0, -0.95), Offset(0.8, 0.5)]), _g);
      case 13: // mushroom
        fill(rect(-0.25, 0, 0.25, 0.85), _w);
        fill(Path()..addArc(Rect.fromLTRB(-0.9, -0.8, 0.9, 0.6), math.pi, math.pi), _r);
        for (final (x, y) in const [(-0.45, -0.25), (0.1, -0.5), (0.5, -0.2)]) {
          c.drawCircle(Offset(x, y), 0.12, Paint()..color = _w);
        }
      case 14: // ball
        fill(circle(0, 0, 0.85), _b);
        line(const Offset(-0.85, 0), const Offset(0.85, 0), _w, 0.2);
      case 15: // block
        fill(Path()..addRRect(RRect.fromLTRBR(-0.75, -0.75, 0.75, 0.75, const Radius.circular(0.15))), _v);
      case 16: // triangle
        fill(_poly(_ring(3, 0.95)), _g);
      case 17: // diamond
        fill(_poly(_ring(4, 0.95)), _c);
      case 18: // plus
        fill(Path.combine(PathOperation.union, rect(-0.3, -0.9, 0.3, 0.9), rect(-0.9, -0.3, 0.9, 0.3)), _r);
      case 19: // ring
        fill(Path.combine(PathOperation.difference, circle(0, 0, 0.85), circle(0, 0, 0.42)), _o);
      case 20: // snowflake
        for (final d in _ring(6, 0.95)) {
          line(Offset.zero, d, _c, 0.16);
        }
      case 21: // eye
        fill(
          Path()
            ..moveTo(-0.95, 0)
            ..quadraticBezierTo(0, -0.9, 0.95, 0)
            ..quadraticBezierTo(0, 0.9, -0.95, 0),
          _w,
        );
        fill(circle(0, 0, 0.32), _b);
      case 22: // smile
        fill(circle(0, 0, 0.85), _y);
        c.drawCircle(const Offset(-0.3, -0.2), 0.11, Paint()..color = _ink);
        c.drawCircle(const Offset(0.3, -0.2), 0.11, Paint()..color = _ink);
        c.drawArc(
          Rect.fromLTRB(-0.45, -0.25, 0.45, 0.5),
          0.3,
          math.pi - 0.6,
          false,
          Paint()
            ..color = _ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.1,
        );
      case 23: // crown
        fill(
          _poly(const [
            Offset(-0.85, 0.6),
            Offset(-0.85, -0.5),
            Offset(-0.4, 0),
            Offset(0, -0.7),
            Offset(0.4, 0),
            Offset(0.85, -0.5),
            Offset(0.85, 0.6),
          ]),
          _y,
        );
      case 24: // flag
        line(const Offset(-0.6, -0.9), const Offset(-0.6, 0.95), _n, 0.14);
        fill(_poly(const [Offset(-0.55, -0.85), Offset(0.85, -0.5), Offset(-0.55, -0.1)]), _r);
      case 25: // note
        line(const Offset(0.3, 0.55), const Offset(0.3, -0.85), _ink, 0.12);
        line(const Offset(0.3, -0.85), const Offset(0.75, -0.55), _ink, 0.12);
        fill(Path()..addOval(Rect.fromLTRB(-0.5, 0.3, 0.38, 0.85)), _v);
      case 26: // balloon
        line(const Offset(0, 0.45), const Offset(0.1, 0.95), _ink, 0.06);
        fill(Path()..addOval(Rect.fromLTRB(-0.55, -0.95, 0.55, 0.5)), _p);
      case 27: // cherries
        line(const Offset(-0.4, 0.3), const Offset(0.3, -0.85), _g, 0.1);
        line(const Offset(0.45, 0.35), const Offset(0.3, -0.85), _g, 0.1);
        fill(circle(-0.45, 0.5, 0.36), _r);
        fill(circle(0.5, 0.55, 0.36), _r);
      case 28: // arrow
        fill(
          _poly(const [
            Offset(-0.9, -0.22),
            Offset(0.15, -0.22),
            Offset(0.15, -0.6),
            Offset(0.95, 0),
            Offset(0.15, 0.6),
            Offset(0.15, 0.22),
            Offset(-0.9, 0.22),
          ]),
          _g,
        );
      case 29: // umbrella
        line(const Offset(0, -0.2), const Offset(0, 0.85), _ink, 0.1);
        fill(Path()..addArc(Rect.fromLTRB(-0.95, -0.85, 0.95, 0.85), math.pi, math.pi), _v);
      default: // carrot
        fill(_poly(const [Offset(-0.35, -0.45), Offset(0.35, -0.45), Offset(0, 0.95)]), _o);
        for (final x in const [-0.25, 0.0, 0.25]) {
          line(Offset(x * 0.5, -0.5), Offset(x * 1.6, -0.95), _g, 0.12);
        }
    }
  }
}
