import 'dart:math' as math;
import 'dart:ui';

import 'package:table_api/table_api.dart';

/// Where things lie on the flat table of [side] (specs/games/krabicka.md "Naproti"), in seat A coordinates:
/// each physical seat's box at its own edge, the dice tray in the middle.
class KrabickaBoard {
  KrabickaBoard(this.side, this.tiles) : rows = tiles <= 9 ? 1 : 2, cols = tiles <= 9 ? tiles : (tiles + 1) ~/ 2 {
    cellW = side * 0.9 / cols;
    tileH = math.min(cellW * 1.4, side * 0.15);
    pad = side * 0.025;
  }

  final double side;
  final int tiles;
  final int rows, cols;
  late final double cellW, tileH, pad;

  /// Side of one die in the tray.
  double get dieSide => side * 0.12;

  /// The box frame of the physical seat at the bottom (A); B's is turned by 180°.
  Rect get _boxA {
    final h = rows * tileH + 2 * pad;
    return Rect.fromLTWH(side * 0.05 - pad, side * 0.975 - h, side * 0.9 + 2 * pad, h);
  }

  Rect _turn(Rect r, Seat p) =>
      p == Seat.a ? r : Rect.fromLTRB(side - r.right, side - r.bottom, side - r.left, side - r.top);

  Rect box(Seat p) => _turn(_boxA, p);

  /// Tile [t] (1-based) of the box at physical seat [p]; the first row lies nearest its owner.
  Rect tile(int t, Seat p) {
    final i = t - 1;
    final row = i ~/ cols, col = i % cols;
    final b = _boxA;
    final r = Rect.fromLTWH(
      b.left + pad + col * cellW + cellW * 0.06,
      b.bottom - pad - (row + 1) * tileH + tileH * 0.05,
      cellW * 0.88,
      tileH * 0.9,
    );
    return _turn(r, p);
  }

  /// The tile of [p]'s box under the flat table point [q], or 0.
  int tileAt(Offset q, Seat p) {
    for (var t = 1; t <= tiles; t++) {
      if (tile(t, p).inflate(cellW * 0.06).contains(q)) return t;
    }
    return 0;
  }

  /// Centre of die [i] of [n] in the tray.
  Offset die(int i, int n) => Offset(side / 2 + (i - (n - 1) / 2) * dieSide * 1.5, side / 2);

  /// The tray in the middle of the table.
  Rect get tray => Rect.fromCenter(center: Offset(side / 2, side / 2), width: dieSide * 3.6, height: dieSide * 1.8);
}
