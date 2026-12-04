import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// The table split in two halves (spec "Naproti"): each physical seat whacks a 3 × 3 grid in its own half. A grid
/// is laid out in its owner's frame (the bottom half, row 0 by the middle line); the top half is the same grid
/// turned by `SeatTransform` in `naproti`, or just moved up in `solo` and `loutky` (nothing turns, 4.5).
class KrtekField {
  KrtekField(this.size, {required this.holes, required this.turnTop});

  final Size size;
  final int holes;
  final bool turnTop;

  int get cols => math.max(1, math.sqrt(holes).ceil());
  int get rows => (holes + cols - 1) ~/ cols;

  /// Side of one grid cell.
  double get cell => math.min(size.width / cols, size.height / 2 / rows);

  /// Physical seat whose half holds [p] (table box coordinates).
  Seat halfOf(Offset p) => p.dy >= size.height / 2 ? Seat.a : Seat.b;

  Offset _own(int i) {
    final gx = (size.width - cols * cell) / 2, gy = size.height / 2 + (size.height / 2 - rows * cell) / 2;
    return Offset(gx + (i % cols + 0.5) * cell, gy + (i ~/ cols + 0.5) * cell);
  }

  /// Centre of hole [i] in the half of physical seat [phys].
  Offset centre(Seat phys, int i) {
    final o = _own(i);
    if (phys == Seat.a) return o;
    return turnTop ? SeatTransform(size).map(o, Seat.b) : o - Offset(0, size.height / 2);
  }

  /// The hole of [phys] under [p], or null; generous, a child's finger is wide.
  int? holeAt(Seat phys, Offset p) {
    for (var i = 0; i < holes; i++) {
      if ((centre(phys, i) - p).distance <= cell * 0.5) return i;
    }
    return null;
  }

  /// Rotation of things in the half of [phys]: they face its owner.
  double facing(Seat phys) => phys == Seat.b && turnTop ? SeatTransform.angleFor(Seat.b) : 0;
}

/// What the painter needs of one physical half.
class KrtekHalf {
  const KrtekHalf({required this.phys, required this.team, required this.holes, required this.hits});

  final Seat phys;

  /// Team colour of the L0 critters (the rules seat of the owner).
  final int team;
  final List<MoleHole> holes;

  /// Holes whacked recently → 0–1 progress of the hit flash.
  final Map<int, double> hits;
}

/// Grass, holes, moles (`critter` figures), golden rings and bombs. A mole rises over [riseTicks] after it pops
/// up and sinks over the last [riseTicks] (spec "Naproti": motion only from `left`).
class KrtekPainter extends CustomPainter {
  KrtekPainter({
    required this.field,
    required this.halves,
    required this.figures,
    required this.upTicks,
    required this.riseTicks,
    required this.timeS,
  });

  final KrtekField field;
  final List<KrtekHalf> halves;
  final FigurePainter figures;
  final int upTicks, riseTicks;
  final double timeS;

  double _rise(MoleHole h) {
    if (h.kind.isEmpty) return 0;
    final out = upTicks - h.left;
    return math.min(1.0, math.min(out + 1, h.left) / math.max(1, riseTicks));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(Tokens.colorKrtekGrass));
    final cell = field.cell;
    final stripe = Paint()..color = const Color(Tokens.colorKrtekGrassAlt);
    for (var y = 0.0; y < h; y += cell) {
      canvas.drawRect(Rect.fromLTWH(0, y, w, cell / 2), stripe);
    }
    canvas.drawLine(
      Offset(0, h / 2),
      Offset(w, h / 2),
      Paint()
        ..color = const Color(Tokens.colorKrtekDivider)
        ..strokeWidth = math.max(3, cell * 0.06),
    );
    final hole = Paint()..color = const Color(Tokens.colorKrtekHole);
    final rim = Paint()..color = const Color(Tokens.colorKrtekHoleRim);
    final gold = Paint()
      ..color = const Color(Tokens.colorKrtekGold)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.06;
    final rx = cell * 0.36, ry = cell * 0.16;
    final moles = <FigureInstance>[];
    for (final half in halves) {
      final facing = field.facing(half.phys);
      final down = Offset(-math.sin(facing), math.cos(facing));
      for (var i = 0; i < half.holes.length; i++) {
        final c = field.centre(half.phys, i);
        final oval = Rect.fromCenter(center: c + down * cell * 0.18, width: 2 * rx, height: 2 * ry);
        canvas.drawOval(oval.inflate(cell * 0.04), rim);
        canvas.drawOval(oval, hole);
        final m = half.holes[i];
        final rise = _rise(m);
        if (m.kind == 'gold') {
          canvas.drawOval(oval.inflate(cell * 0.08), gold..color = gold.color.withValues(alpha: rise));
        }
        if (m.kind == 'bomb' && rise > 0) _bomb(canvas, c, cell * 0.24 * rise);
        if (m.kind == 'mole' || m.kind == 'gold') {
          moles.add(
            FigureInstance(
              team: half.team,
              role: Role.critter,
              feet: c + down * cell * 0.2,
              scale: rise,
              facing: facing,
              phase: i / 7,
            ),
          );
        }
        final hit = half.hits[i];
        if (hit != null) _star(canvas, c, cell * 0.42 * (0.6 + 0.4 * hit), 1 - hit);
      }
    }
    figures.paint(canvas, moles, timeS: timeS, heightDp: cell * 0.78);
  }

  void _bomb(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(c, r, Paint()..color = const Color(Tokens.colorKrtekBomb));
    canvas.drawCircle(
      c - Offset(r * 0.35, r * 0.35),
      r * 0.25,
      Paint()..color = const Color(Tokens.colorKrtekBombShine),
    );
    final top = c - Offset(0, r);
    canvas.drawLine(
      top,
      top - Offset(-r * 0.3, r * 0.45),
      Paint()
        ..color = const Color(Tokens.colorKrtekFuse)
        ..strokeWidth = r * 0.16,
    );
    final flicker = 0.7 + 0.3 * math.sin(timeS * 30);
    canvas.drawCircle(
      top - Offset(-r * 0.3, r * 0.5),
      r * 0.18 * flicker,
      Paint()..color = const Color(Tokens.colorKrtekSpark),
    );
  }

  /// A burst where a hole was whacked; [alpha] fades it out.
  void _star(Canvas canvas, Offset c, double r, double alpha) {
    final p = Path();
    for (var k = 0; k < 16; k++) {
      final a = k * math.pi / 8;
      final rr = k.isEven ? r : r * 0.45;
      final o = c + Offset(math.cos(a), math.sin(a)) * rr;
      k == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    p.close();
    final color = const Color(Tokens.colorKrtekHit);
    canvas.drawPath(p, Paint()..color = color.withValues(alpha: color.a * alpha.clamp(0.0, 1.0)));
  }

  @override
  bool shouldRepaint(KrtekPainter old) => true;
}
