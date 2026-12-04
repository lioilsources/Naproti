import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// The table split in two halves (spec "Naproti"): each physical seat has its own copy of the challenge in its
/// half. A copy is laid out in its owner's frame (the bottom half of the table box, the middle line at the top);
/// the top half is the same copy turned by `SeatTransform` in `naproti`, or just moved up in `solo` and `loutky`.
class KdodrivField {
  KdodrivField(this.size, {required this.turnTop});

  final Size size;
  final bool turnTop;

  /// Marble slots of the count tray.
  static const marbleCols = 4, marbleRows = 3;

  double get w => size.width;
  double get hh => size.height / 2;
  double get top => size.height / 2;

  /// Physical seat whose half holds [p] (table box coordinates).
  Seat halfOf(Offset p) => p.dy >= size.height / 2 ? Seat.a : Seat.b;

  /// A point of the owner's frame → table box, for the half of [phys].
  Offset toTable(Seat phys, Offset own) {
    if (phys == Seat.a) return own;
    return turnTop ? SeatTransform(size).map(own, Seat.b) : own - Offset(0, hh);
  }

  /// A table box point → the owner's frame of [phys] (the inverse of [toTable]).
  Offset toOwn(Seat phys, Offset p) {
    if (phys == Seat.a) return p;
    return turnTop ? SeatTransform(size).map(p, Seat.b) : p + Offset(0, hh);
  }

  /// Turns [canvas] so that drawing in the owner's frame lands in the half of [phys].
  void applyTo(Canvas canvas, Seat phys) {
    if (phys == Seat.a) return;
    if (turnTop) {
      SeatTransform(size).apply(canvas, Seat.b);
    } else {
      canvas.translate(0, -hh);
    }
  }

  /// The owner's half in its own frame.
  Rect get half => Rect.fromLTWH(0, top, w, hh);

  // Wake: one figure in the middle of the half.
  Offset get figureFeet => Offset(w / 2, top + hh * 0.8);
  double get figureHeight => math.min(hh * 0.6, w * 0.45);
  Offset get figureCentre => Offset(w / 2, top + hh * 0.5);
  double get figureReach => math.min(w, hh) * 0.42;

  // Find: the target by the middle line, the grid below it.
  Rect get targetBox => Rect.fromCenter(center: Offset(w / 2, top + hh * 0.16), width: hh * 0.24, height: hh * 0.24);

  int gridCols(int cells) => cells <= 4 ? 2 : 3;
  int gridRows(int cells) => (cells + gridCols(cells) - 1) ~/ gridCols(cells);

  Rect cellRect(int i, int cells) {
    final cols = gridCols(cells), rows = gridRows(cells);
    final areaTop = top + hh * 0.33, areaH = hh * 0.63;
    final cell = math.min(w * 0.92 / cols, areaH / rows);
    final left = (w - cols * cell) / 2, gy = areaTop + (areaH - rows * cell) / 2;
    return Rect.fromLTWH(left + (i % cols) * cell, gy + (i ~/ cols) * cell, cell, cell).deflate(cell * 0.05);
  }

  // Count: the tray by the middle line, the number buttons by the owner's edge.
  Rect get tray => Rect.fromLTRB(w * 0.06, top + hh * 0.05, w * 0.94, top + hh * 0.62);

  ({Offset at, double r}) marble(({int slot, int jx, int jy}) m) {
    final t = tray.deflate(tray.shortestSide * 0.06);
    final sw = t.width / marbleCols, sh = t.height / marbleRows;
    final c = Offset(t.left + (m.slot % marbleCols + 0.5) * sw, t.top + (m.slot ~/ marbleCols + 0.5) * sh);
    return (at: c + Offset(sw * m.jx / 100, sh * m.jy / 100), r: math.min(sw, sh) * 0.3);
  }

  Rect buttonRect(int i, int n) {
    final slot = w * 0.92 / n;
    final side = math.min(slot * 0.88, hh * 0.3);
    final cx = w * 0.04 + (i + 0.5) * slot;
    return Rect.fromCenter(center: Offset(cx, top + hh * 0.81), width: side, height: side);
  }

  /// What the owner of [phys] taps at the table point [p] in challenge [s], or null.
  int? pickAt(Seat phys, Offset p, KdodrivState s) {
    final o = toOwn(phys, p);
    switch (s.kind) {
      case 0:
        return (o - figureCentre).distance <= figureReach ? 0 : null;
      case 1:
        for (var i = 0; i < s.grid.length; i++) {
          if (cellRect(i, s.grid.length).contains(o)) return i;
        }
      default:
        for (var i = 0; i < s.options.length; i++) {
          if (buttonRect(i, s.options.length).inflate(4).contains(o)) return i;
        }
    }
    return null;
  }

  /// The centre of [pick] in the half of [phys] (tests and hints).
  Offset pickCentre(Seat phys, KdodrivState s, int pick) => toTable(phys, switch (s.kind) {
    0 => figureCentre,
    1 => cellRect(pick, s.grid.length).center,
    _ => buttonRect(pick, s.options.length).center,
  });
}
