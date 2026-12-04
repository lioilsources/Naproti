import 'dart:math' as math;
import 'dart:ui';

import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Where things lie on the flat table (specs/games/sneci.md "Naproti"), in physical table coordinates of a
/// [side]² box: six lanes across the table (snail 0 at the top), start on the left, finish on the right as seat A
/// sees it, and per physical seat a die at its right corner. Nothing turns, not even after the draw.
class SneciBoard {
  SneciBoard(this.side, this.length);

  static const _top = 0.15, _bottom = 0.85, _left = 0.04, _right = 0.96, _corner = 0.1;

  final double side;

  /// Steps from the start to the finish; the lane has `length + 1` fields.
  final int length;

  double get laneH => side * (_bottom - _top) / sneciSnails;
  double get fieldW => side * (_right - _left) / (length + 1);

  /// The smallest field edge (for the seesaw's safe tilt).
  double get cell => math.min(laneH, fieldW);

  Rect get track => Rect.fromLTRB(side * _left, side * _top, side * _right, side * _bottom);

  /// The band of lane [i].
  Rect lane(int i) => Rect.fromLTWH(track.left, track.top + laneH * i, track.width, laneH);

  /// Field [pos] of lane [i]; [pos] may be fractional while a snail crawls.
  Offset at(int i, double pos) => Offset(track.left + fieldW * (pos + 0.5), track.top + laneH * (i + 0.5));

  /// The lane under [p], or null outside the track.
  int? laneAt(Offset p) {
    if (!track.contains(p)) return null;
    return ((p.dy - track.top) / laneH).floor().clamp(0, sneciSnails - 1);
  }

  /// Die of physical seat [p]: its right corner (A bottom-right, B top-left).
  Offset die(Seat p) => p == Seat.a
      ? Offset(side * (1 - _corner), side * (1 - _corner * 0.75))
      : Offset(side * _corner, side * _corner * 0.75);

  double get dieSide => side * 0.11;
}
