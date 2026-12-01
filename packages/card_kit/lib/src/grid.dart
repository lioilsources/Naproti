import 'dart:math' as math;
import 'dart:ui';

/// Tiles lie in [cols] × [rows] on the table with the live-picture aspect 8 : 11 (specs/art-delivery.md).
/// Coordinates are rules coordinates of seat A (row 0 at seat B's edge) inside a box of [size].
class TileGrid {
  TileGrid(this.size, {required this.cols, required this.rows, this.gapRatio = 0.08, this.aspect = 8 / 11}) {
    // tile width w, gap g = w·gapRatio, tile height w/aspect
    final wByWidth = size.width / (cols + (cols + 1) * gapRatio);
    final hUnit = 1 / aspect;
    final wByHeight = size.height / (rows * hUnit + (rows + 1) * gapRatio);
    tile = Size(math.min(wByWidth, wByHeight), math.min(wByWidth, wByHeight) / aspect);
    gap = tile.width * gapRatio;
    final w = cols * tile.width + (cols + 1) * gap, h = rows * tile.height + (rows + 1) * gap;
    origin = Offset((size.width - w) / 2 + gap, (size.height - h) / 2 + gap);
  }

  /// Width over height of a grid with [cols] × [rows] tiles, for `TableLayout.compute(aspect:)`.
  static double aspectOf(int cols, int rows, {double gapRatio = 0.08, double aspect = 8 / 11}) =>
      (cols + (cols + 1) * gapRatio) / (rows / aspect + (rows + 1) * gapRatio);

  final Size size;
  final int cols, rows;
  final double gapRatio, aspect;
  late final Size tile;
  late final double gap;
  late final Offset origin;

  int get count => cols * rows;

  Rect rect(int i) {
    final r = i ~/ cols, c = i % cols;
    return Rect.fromLTWH(
      origin.dx + c * (tile.width + gap),
      origin.dy + r * (tile.height + gap),
      tile.width,
      tile.height,
    );
  }

  /// The tile under [p], also within half a gap around it (touch is generous, 4.1), or -1.
  int indexAt(Offset p) {
    final c = ((p.dx - origin.dx + gap / 2) / (tile.width + gap)).floor();
    final r = ((p.dy - origin.dy + gap / 2) / (tile.height + gap)).floor();
    if (c < 0 || r < 0 || c >= cols || r >= rows) return -1;
    return r * cols + c;
  }
}

/// Horizontal squash of a flipping tile at progress [t] (0 = back up, 1 = face up) and which side shows.
({double scaleX, bool face}) flipAt(double t) {
  final k = t.clamp(0.0, 1.0);
  return (scaleX: (math.cos(math.pi * k)).abs().clamp(0.02, 1.0), face: k >= 0.5);
}
