import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:table_api/table_api.dart';

/// Where things lie on the Petr table (specs/games/petr.md, Naproti), in the flat table box:
/// a hand strip at each physical edge and the middle with the face-down cards to draw from.
class PetrLayout {
  const PetrLayout(this.table, {required this.stripShare, required this.fanShare, required this.cardAspect});

  final Size table;
  final double stripShare, fanShare;

  /// Card width / height.
  final double cardAspect;

  double get stripH => table.height * stripShare;

  /// The hand strip of physical seat [phys]: B at the top edge, A at the bottom.
  Rect strip(Seat phys) => phys == Seat.b
      ? Rect.fromLTWH(0, 0, table.width, stripH)
      : Rect.fromLTWH(0, table.height - stripH, table.width, stripH);

  Rect get middle => Rect.fromLTWH(0, stripH, table.width, table.height - 2 * stripH);

  Size get mid => middle.size;

  double get fanCardH => mid.height * fanShare;
  double get fanCardW => fanCardH * cardAspect;

  /// Card [i] of [n] face-down cards in the middle (middle box, flat). [reversed]: the holder's strip is turned,
  /// so its index 0 lies on the right of the screen.
  Rect fan(int i, int n, {bool reversed = false}) {
    final cw = fanCardW, ch = fanCardH;
    final avail = mid.width * 0.94;
    final step = n <= 1 ? 0.0 : math.min(cw * 1.1, (avail - cw) / (n - 1));
    final left = (mid.width - cw - step * (n - 1)) / 2;
    final k = reversed ? n - 1 - i : i;
    return Rect.fromLTWH(left + step * k, (mid.height - ch) / 2, cw, ch);
  }

  /// The topmost face-down card at [p] (middle box, flat), or null. Cards further right lie on top.
  int? fanAt(Offset p, int n, {bool reversed = false}) {
    for (var k = n - 1; k >= 0; k--) {
      final i = reversed ? n - 1 - k : k;
      if (fan(i, n, reversed: reversed).contains(p)) return i;
    }
    return null;
  }

  /// The last discarded pair of physical seat [phys], small by its side of the middle (middle box, flat).
  Rect lastPair(Seat phys) {
    final ch = mid.height * (1 - fanShare) / 2 * 0.8;
    final w = ch * cardAspect * 1.6;
    final gap = (mid.height - fanCardH) / 2 - ch;
    return phys == Seat.a
        ? Rect.fromLTWH(mid.width * 0.04, mid.height - ch - gap / 2, w, ch)
        : Rect.fromLTWH(mid.width * 0.96 - w, gap / 2, w, ch);
  }
}
