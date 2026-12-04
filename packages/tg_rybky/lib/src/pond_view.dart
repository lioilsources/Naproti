import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'pond.dart';

/// The pond fitted into the table box (spec "Naproti"): drawn from above, nothing turns for a seat. When the rules
/// seat A sits at the top ([flip]), the whole pond is turned about its centre so each player's half is at their edge.
class PondView {
  PondView(this.size, {required this.width, required this.height, required this.flip})
    : k = math.min(size.width / width, size.height / height);

  final Size size;
  final int width, height;
  final bool flip;

  /// Logical px per pond unit.
  final double k;

  Offset get _origin => Offset((size.width - width * k) / 2, (size.height - height * k) / 2);

  Offset _turn(Offset p) => flip ? Offset(size.width - p.dx, size.height - p.dy) : p;

  /// Pond point → table box point.
  Offset toScreen(num x, num y) => _turn(_origin + Offset(x * k, y * k));

  /// Table box point → pond point, rounded and kept in the pond.
  ({int x, int y}) toPond(Offset local) {
    final p = (_turn(local) - _origin) / k;
    return (x: p.dx.round().clamp(0, width).toInt(), y: p.dy.round().clamp(0, height).toInt());
  }

  /// Physical seat whose half holds a table box point (the finger belongs there, 4.3).
  Seat halfOf(Offset local) => local.dy >= size.height / 2 ? Seat.a : Seat.b;

  /// Middle of the bank of physical seat [phys].
  Offset bankOf(Seat phys) => Offset(size.width / 2, phys == Seat.a ? size.height : 0);
}

/// A cast drawn for a moment: the line from the caster's bank, a ripple on a miss or the fish reeled in.
class CastMark {
  const CastMark({required this.phys, required this.at, required this.fish, required this.t});

  final Seat phys;

  /// Where the hook went in, table box.
  final Offset at;

  /// The caught fish (pond units at the catch), null for a miss.
  final Fish? fish;

  /// 0–1 progress.
  final double t;
}

const _fishColors = [Tokens.colorRybkyFishS, Tokens.colorRybkyFishM, Tokens.colorRybkyFishL];

class PondPainter extends CustomPainter {
  PondPainter({
    required this.view,
    required this.fish,
    required this.config,
    required this.images,
    required this.marks,
    required this.wave,
  });

  final PondView view;
  final List<Fish> fish;
  final RybkyConfig config;

  /// `props.fish_s|m|l` from the world, null = code drawing (L0).
  final List<ui.Image?> images;
  final List<CastMark> marks;

  /// Seconds, for the water's slow shimmer.
  final double wave;

  @override
  void paint(Canvas canvas, Size size) {
    final v = view;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(Tokens.colorRybkyWater));
    final deep = Paint()..color = const Color(Tokens.colorRybkyWaterDeep);
    canvas.drawOval(
      Rect.fromCenter(center: size.center(Offset.zero), width: size.width * 0.8, height: size.height * 0.55),
      deep,
    );
    final bankH = config.bank * v.k * 0.55;
    final bank = Paint()..color = const Color(Tokens.colorRybkyBank);
    final reed = Paint()
      ..color = const Color(Tokens.colorRybkyReed)
      ..strokeWidth = math.max(2, v.k * 8)
      ..strokeCap = StrokeCap.round;
    for (final top in [true, false]) {
      final y0 = top ? 0.0 : size.height - bankH;
      canvas.drawRect(Rect.fromLTWH(0, y0, size.width, bankH), bank);
      for (var i = 0; i < 9; i++) {
        final x = size.width * (i + 0.5) / 9;
        final sway = math.sin(wave * 1.3 + i) * bankH * 0.15;
        final base = top ? bankH : y0;
        final tip = top ? bankH * 1.5 : y0 - bankH * 0.5;
        canvas.drawLine(Offset(x, base), Offset(x + sway, tip), reed);
      }
    }
    _dashes(canvas, size);
    for (final f in fish) {
      _fish(canvas, f, v.toScreen(f.x, f.y), 1);
    }
    for (final m in marks) {
      _mark(canvas, m);
    }
  }

  void _dashes(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(Tokens.colorRybkyMiddle)
      ..strokeWidth = 2;
    final y = size.height / 2, step = size.width / 20;
    for (var x = 0.0; x < size.width; x += 2 * step) {
      canvas.drawLine(Offset(x, y), Offset(x + step, y), p);
    }
  }

  void _mark(Canvas canvas, CastMark m) {
    final bank = view.bankOf(m.phys);
    final f = m.fish;
    if (f == null) {
      final ripple = Paint()
        ..color = Color(Tokens.colorRybkyRipple).withValues(alpha: 0.4 * (1 - m.t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (final r in [0.5, 1.0]) {
        canvas.drawCircle(m.at, (config.reach + config.fishR[0]) * view.k * r * (0.4 + m.t), ripple);
      }
      _line(canvas, bank, m.at, 1 - m.t);
      return;
    }
    // Reeled in: the fish flies from the hook to the caster's bank and shrinks.
    final at = Offset.lerp(m.at, bank, Curves.easeIn.transform(m.t))!;
    _line(canvas, bank, at, 1);
    _fish(canvas, f, at, 1 - 0.5 * m.t, wiggle: m.t);
  }

  void _line(Canvas canvas, Offset from, Offset to, double alpha) {
    canvas.drawLine(
      from,
      to,
      Paint()
        ..color = Color(Tokens.colorRybkyLine).withValues(alpha: 0.8 * alpha)
        ..strokeWidth = 1.5,
    );
  }

  void _fish(Canvas canvas, Fish f, Offset c, double scale, {double wiggle = 0}) {
    final r = config.fishR[f.size] * view.k * scale;
    // Screen direction: the turned pond swims the other way.
    final left = (f.vx < 0) != view.flip;
    final angle =
        math.atan2(f.vy * (view.flip ? -1 : 1), f.vx.abs() + 1e-6) * (left ? -1 : 1) * 0.6 +
        math.sin(wiggle * 20) * 0.3;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    if (left) canvas.scale(-1, 1);
    final img = images[f.size];
    if (img != null) {
      final w = r * 2.4, h = w * img.height / img.width;
      canvas.drawImageRect(
        img,
        Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      _codeFish(canvas, f.size, r);
    }
    canvas.restore();
  }

  /// L0 fish facing right: tail, body, fin and eye.
  static void _codeFish(Canvas canvas, int size, double r) {
    final body = Paint()..color = Color(_fishColors[size]);
    final tail = Path()
      ..moveTo(-r * 0.7, 0)
      ..lineTo(-r * 1.25, -r * 0.5)
      ..lineTo(-r * 1.25, r * 0.5)
      ..close();
    canvas.drawPath(tail, body);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 1.9, height: r * 1.15), body);
    final fin = Path()
      ..moveTo(-r * 0.2, -r * 0.1)
      ..quadraticBezierTo(r * 0.1, -r * 0.45, r * 0.25, -r * 0.05)
      ..close();
    canvas.drawPath(fin, Paint()..color = const Color(Tokens.colorRybkyFin));
    canvas.drawCircle(
      Offset(r * 0.5, -r * 0.12),
      math.max(1.5, r * 0.12),
      Paint()..color = const Color(Tokens.colorRybkyEye),
    );
  }

  @override
  bool shouldRepaint(PondPainter old) => true;
}
