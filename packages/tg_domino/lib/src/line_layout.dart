import 'dart:math' as math;
import 'dart:ui';

/// One tile of the line on the table: its rect (rules frame of seat A) and which half shows which number.
class LineSlot {
  const LineSlot(this.rect, this.first, this.second, {required this.vertical});

  final Rect rect;

  /// The half at the top (vertical) or on the left (horizontal), and the other one.
  final int first, second;
  final bool vertical;
}

typedef _Cell = (int, int);

/// The snake around the table centre (specs/games/domino.md "Naproti"): the first tile in the middle, the right
/// arm runs right and turns down, the left arm is its point mirror. Cells are half a tile; [cols] across.
class LineLayout {
  LineLayout(this.side, this.cols, List<(int, int)> line, int origin) {
    final right = _arm(line.length - origin - 1 + 1, cols);
    final left = _arm(origin + 1, cols);
    var maxY = 1;
    for (final (a, b) in [...right, ...left]) {
      maxY = math.max(maxY, math.max(a.$2.abs(), b.$2.abs()));
    }
    unit = math.min(side / (cols + 1), side / (2 * maxY + 2));
    if (line.isEmpty) {
      rightEnd = leftEnd = _rect((cols ~/ 2 - 1, 0), (cols ~/ 2, 0)).center;
      return;
    }
    final (l0, r0) = line[origin];
    _add((cols ~/ 2 - 1, 0), (cols ~/ 2, 0), l0, r0);
    for (var k = 0; k < line.length - origin - 1; k++) {
      final (l, r) = line[origin + 1 + k];
      _add(right[k].$1, right[k].$2, l, r);
    }
    for (var k = 0; k < origin; k++) {
      final (l, r) = line[origin - 1 - k];
      _add(_mirror(left[k].$1), _mirror(left[k].$2), r, l);
    }
    rightEnd = _rect(right.last.$1, right.last.$2).center;
    leftEnd = _rect(_mirror(left.last.$1), _mirror(left.last.$2)).center;
  }

  final double side;
  final int cols;
  late final double unit;
  final List<LineSlot> slots = [];

  /// Where the next tile at each end would lie (the end markers).
  late final Offset leftEnd, rightEnd;

  _Cell _mirror(_Cell c) => (cols - 1 - c.$1, -c.$2);

  Rect _cell(_Cell c) => Rect.fromCenter(
    center: Offset(side / 2 + (c.$1 - cols / 2 + 0.5) * unit, side / 2 + c.$2 * unit),
    width: unit,
    height: unit,
  );

  Rect _rect(_Cell a, _Cell b) => _cell(a).expandToInclude(_cell(b)).deflate(unit * 0.04);

  /// Adds a tile whose number [na] lies on cell [a] and [nb] on [b].
  void _add(_Cell a, _Cell b, int na, int nb) {
    final vertical = a.$1 == b.$1;
    final aFirst = vertical ? a.$2 < b.$2 : a.$1 < b.$1;
    slots.add(LineSlot(_rect(a, b), aFirst ? na : nb, aFirst ? nb : na, vertical: vertical));
  }

  /// [n] tiles of the right arm going out from the centre tile: (cell next to the centre side, outer cell).
  static List<(_Cell, _Cell)> _arm(int n, int cols) {
    final out = <(_Cell, _Cell)>[];
    var x = cols ~/ 2 + 1, y = 0, dir = 1;
    for (var k = 0; k < n; k++) {
      if (x >= 0 && x < cols && x + dir >= 0 && x + dir < cols) {
        out.add(((x, y), (x + dir, y)));
        x += 2 * dir;
      } else {
        final xl = x - dir;
        out.add(((xl, y + 1), (xl, y + 2)));
        y += 2;
        dir = -dir;
        x = xl + dir;
      }
    }
    return out;
  }
}
