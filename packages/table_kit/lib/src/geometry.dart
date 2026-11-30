import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:table_api/table_api.dart';

/// specs/table.md 4.1: the screen as three bands, apron B (top, turned 180°), table, apron A.
class TableLayout {
  const TableLayout({required this.apronA, required this.apronB, required this.table, required this.size});

  final Rect apronA, apronB, table;
  final Size size;

  /// [square] boards take `min(W, H − 2·apronMin)`; others take the full width with [aspect] (w/h).
  /// The safe inset is the larger of the top and bottom insets, used on both edges (4.1).
  /// [puppets]: both aprons at the bottom, nothing turned (mode `loutky`).
  factory TableLayout.compute(
    Size size, {
    required double topInset,
    required double bottomInset,
    required double apronMin,
    bool square = true,
    double aspect = 1,
    bool puppets = false,
  }) {
    final inset = math.max(topInset, bottomInset);
    final usable = size.height - 2 * inset;
    final double tableH, tableW;
    if (square) {
      tableW = math.max(0, math.min(size.width, usable - 2 * apronMin));
      tableH = tableW;
    } else {
      tableW = size.width;
      tableH = math.max(0, math.min(size.width / aspect, usable - 2 * apronMin));
    }
    final apronH = (usable - tableH) / 2;
    if (puppets) {
      final top = inset;
      final table = Rect.fromLTWH((size.width - tableW) / 2, top, tableW, tableH);
      final bandH = usable - tableH;
      return TableLayout(
        table: table,
        apronB: Rect.fromLTWH(0, top + tableH, size.width, bandH / 2),
        apronA: Rect.fromLTWH(0, top + tableH + bandH / 2, size.width, bandH / 2),
        size: size,
      );
    }
    return TableLayout(
      apronB: Rect.fromLTWH(0, inset, size.width, apronH),
      table: Rect.fromLTWH((size.width - tableW) / 2, inset + apronH, tableW, tableH),
      apronA: Rect.fromLTWH(0, inset + apronH + tableH, size.width, apronH),
      size: size,
    );
  }

  /// Which band a screen point is in: seat A or B apron, or null for the table and the margins.
  Seat? apronAt(Offset p) => apronA.contains(p)
      ? Seat.a
      : apronB.contains(p)
      ? Seat.b
      : null;
}

/// The only place where things turn by 180° for seat B (specs/table.md 4.2).
/// Points are in a box of [size]; seat A sees it as is, seat B rotated about the centre.
class SeatTransform {
  const SeatTransform(this.size);

  final Size size;

  /// A point as seen by [seat] → the same point in seat A coordinates (and back: it is an involution).
  Offset map(Offset p, Seat seat) => seat == Seat.a ? p : Offset(size.width - p.dx, size.height - p.dy);

  /// Turns the canvas so that drawing in seat A coordinates appears as [seat] sees it.
  void apply(Canvas canvas, Seat seat) {
    if (seat == Seat.a) return;
    canvas.translate(size.width, size.height);
    canvas.rotate(math.pi);
  }

  /// Rotation in radians of things that face [seat].
  static double angleFor(Seat seat) => seat == Seat.a ? 0 : math.pi;
}

/// The seesaw (specs/table.md 4.8): the flat table of [size] tilted about its horizontal middle axis
/// and drawn in perspective. Positive [deg] brings A's edge (bottom) closer, negative B's edge.
/// The near edge keeps the full table width; only the view changes, never the rules.
class TableProjection {
  TableProjection(this.size, {required this.deg, required this.camera})
    : _sin = math.sin(deg * math.pi / 180),
      _cos = math.cos(deg * math.pi / 180) {
    _d = camera * size.height;
    final h = size.height / 2;
    _k = (_d - h * _sin.abs()) / _d;
  }

  final Size size;
  final double deg, camera;
  final double _sin, _cos;
  late final double _d, _k;

  double get _cx => size.width / 2;
  double get _cy => size.height / 2;

  /// Flat table point → screen point (same box).
  Offset toScreen(Offset p) {
    final x = p.dx - _cx, y = p.dy - _cy;
    final w = _d - y * _sin;
    return Offset(_cx + _k * _d * x / w, _cy + _k * _d * y * _cos / w);
  }

  /// Screen point → flat table point (inverse of [toScreen]).
  Offset toBoard(Offset q) {
    final xs = (q.dx - _cx) / _k, ys = (q.dy - _cy) / _k;
    final y = ys * _d / (_d * _cos + ys * _sin);
    final s = _d / (_d - y * _sin);
    return Offset(_cx + xs / s, _cy + y);
  }

  /// How much a figure standing on [p] shrinks or grows with depth (1 = flat table).
  double depthScale(Offset p) => _k * _d / (_d - (p.dy - _cy) * _sin);

  /// The projective map of [toScreen] as a column-major 4×4 matrix for `Canvas.transform`.
  Float64List get matrix {
    // Homogeneous 2D: [X·w, Y·w, w] = M · [x, y, 1] with x, y absolute.
    final kd = _k * _d;
    final g = -_sin, i0 = _d + _cy * _sin; // w = g·y_abs + i0
    final a = kd, b = -_cx * _sin, c = _cx * i0 - kd * _cx;
    final e = kd * _cos - _cy * _sin, f = _cy * i0 - (kd * _cos) * _cy;
    // Normalise so the homogeneous constant is 1.
    final n = i0;
    return Float64List.fromList([
      a / n, 0, 0, 0, //
      b / n, e / n, 0, g / n, //
      0, 0, 1, 0, //
      c / n, f / n, 0, 1, //
    ]);
  }

  /// Width of the far edge relative to the near edge.
  double get farEdgeRatio => (_d - size.height / 2 * _sin.abs()) / (_d + size.height / 2 * _sin.abs());

  /// The smallest side of a [cell]-sized square at the far edge after projection.
  double farCellMin(double cell) {
    final farY = deg >= 0 ? 0.0 : size.height;
    final step = deg >= 0 ? cell : -cell;
    final p0 = toScreen(Offset(_cx, farY)), p1 = toScreen(Offset(_cx, farY + step));
    final p2 = toScreen(Offset(_cx + cell, farY));
    return math.min((p1.dy - p0.dy).abs(), (p2.dx - p0.dx).abs());
  }

  /// The largest angle up to [deg] whose far cells keep at least [minDp] (4.8 "Mez"), in 1° steps.
  static double safeDeg(Size size, double cell, {required double deg, required double camera, required double minDp}) {
    for (var d = deg; d > 0; d -= 1) {
      if (TableProjection(size, deg: d, camera: camera).farCellMin(cell) >= minDp) return d;
    }
    return 0;
  }
}

/// The seesaw swing (4.8): from [from] to [to] degrees with [bounce] damped after-swings; t in 0–1.
double seesawAngle(double from, double to, double t, int bounce) {
  if (t >= 1) return to;
  if (t <= 0) return from;
  final decay = (1 - t) * (1 - t);
  return to + (from - to) * decay * math.cos(math.pi * (bounce + 0.5) * t);
}
