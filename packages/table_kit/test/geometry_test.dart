import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

void main() {
  const size = Size(360, 360);

  group('TableLayout', () {
    test('aprons are equal and the larger inset is used on both edges', () {
      final l = TableLayout.compute(const Size(360, 780), topInset: 47, bottomInset: 34, apronMin: 96);
      expect(l.apronA.height, closeTo(l.apronB.height, 1e-9));
      expect(l.apronB.top, 47);
      expect(780 - l.apronA.bottom, 47);
      expect(l.table.width, 360);
      expect(l.apronAt(l.apronA.center), Seat.a);
      expect(l.apronAt(l.table.center), isNull);
    });

    test('a tall square table leaves at least apronMin', () {
      final l = TableLayout.compute(const Size(800, 900), topInset: 0, bottomInset: 0, apronMin: 96);
      expect(l.table.height, 900 - 2 * 96);
      expect(l.apronA.height, 96);
    });

    test('puppets put both aprons at the bottom', () {
      final l = TableLayout.compute(const Size(360, 780), topInset: 0, bottomInset: 0, apronMin: 96, puppets: true);
      expect(l.apronB.top, greaterThan(l.table.bottom - 1e-9));
      expect(l.apronA.top, greaterThan(l.apronB.top));
    });
  });

  test('SeatTransform is an involution and turns B by 180°', () {
    const t = SeatTransform(Size(300, 500));
    const p = Offset(10, 40);
    expect(t.map(p, Seat.a), p);
    expect(t.map(p, Seat.b), const Offset(290, 460));
    expect(t.map(t.map(p, Seat.b), Seat.b), p);
  });

  group('TableProjection', () {
    final grid = [
      for (var x = 0.0; x <= 360; x += 45)
        for (var y = 0.0; y <= 360; y += 45) Offset(x, y),
    ];

    test('toBoard(toScreen(p)) == p for every angle', () {
      for (final deg in [-25.0, -16.0, -3.0, 0.0, 3.0, 16.0, 25.0]) {
        final pr = TableProjection(size, deg: deg, camera: 2.5);
        for (final p in grid) {
          final q = pr.toBoard(pr.toScreen(p));
          expect((q - p).distance, lessThan(1e-6), reason: '$deg° $p');
        }
      }
    });

    test('tilt towards B is tilt towards A turned 180°', () {
      final a = TableProjection(size, deg: 16, camera: 2.5);
      final b = TableProjection(size, deg: -16, camera: 2.5);
      const t = SeatTransform(size);
      for (final p in grid) {
        final viaB = t.map(b.toScreen(t.map(p, Seat.b)), Seat.b);
        expect((viaB - a.toScreen(p)).distance, lessThan(1e-6));
      }
    });

    test('near edge keeps the full width, far edge about a tenth narrower', () {
      final pr = TableProjection(size, deg: 16, camera: 2.5);
      expect(pr.toScreen(const Offset(0, 360)).dx, closeTo(0, 1e-9));
      expect(pr.toScreen(const Offset(360, 360)).dx, closeTo(360, 1e-9));
      expect(pr.farEdgeRatio, closeTo(0.9, 0.02));
      expect(pr.depthScale(const Offset(180, 360)), closeTo(1, 1e-9));
      expect(pr.depthScale(const Offset(180, 0)), lessThan(1));
    });

    test('the canvas matrix matches toScreen', () {
      final pr = TableProjection(size, deg: 16, camera: 2.5);
      final m = pr.matrix;
      for (final p in grid) {
        final w = m[3] * p.dx + m[7] * p.dy + m[15];
        final x = (m[0] * p.dx + m[4] * p.dy + m[12]) / w;
        final y = (m[1] * p.dx + m[5] * p.dy + m[13]) / w;
        expect((Offset(x, y) - pr.toScreen(p)).distance, lessThan(1e-6));
      }
    });

    test('8×8 on a 360 dp phone keeps far cells at 36 dp; the limit lowers the angle', () {
      const cell = 45.0;
      final pr = TableProjection(size, deg: 16, camera: 2.5);
      expect(pr.farCellMin(cell), greaterThanOrEqualTo(36));
      expect(TableProjection.safeDeg(size, cell, deg: 16, camera: 2.5, minDp: 36), 16);
      // A 15×15 board on the same phone cannot tilt at all without breaking the 36 dp limit.
      expect(TableProjection.safeDeg(size, 24, deg: 16, camera: 2.5, minDp: 36), 0);
    });
  });

  test('seesaw swing starts at from, ends at to and overshoots', () {
    expect(seesawAngle(16, -16, 0, 2), 16);
    expect(seesawAngle(16, -16, 1, 2), -16);
    final ts = [for (var i = 1; i < 100; i++) seesawAngle(16, -16, i / 100, 2)];
    expect(ts.any((d) => d < -16), isTrue);
  });
}
