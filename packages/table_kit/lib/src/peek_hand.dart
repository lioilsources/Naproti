import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'peek.dart';
import 'setup.dart';

/// Where the cards of a [PeekHand] lie (specs/table.md 4.4), in the owner's frame (the owner's edge at the bottom).
class PeekHandLayout {
  const PeekHandLayout(this.size, this.count, this.tuning, {this.selected = const {}});

  final Size size;
  final int count;
  final TuningTablePeek tuning;
  final Set<int> selected;

  /// Card [i] at [reveal] (0 hidden … 1 shown); [under] the card under the holding finger.
  Rect rect(int i, double reveal, {int? under}) {
    final t = reveal.clamp(0.0, 1.0);
    final w = size.width, h = size.height;
    final hiddenH = h * tuning.handShare;
    final ch = hiddenH * lerpDouble(1, tuning.revealScale, t)!;
    final cw = ch * tuning.cardAspect;
    final step = count <= 1 ? 0.0 : math.max(0.0, math.min(cw * 1.08, (w - cw) / (count - 1)));
    final left = (w - cw - step * (count - 1)) / 2;
    final bottom = lerpDouble((h + hiddenH) / 2, h * (1 - tuning.edgeInset), t)!;
    var lift = selected.contains(i) ? tuning.selectLift : 0.0;
    if (i == under) lift += tuning.selectLift / 2;
    return Rect.fromLTWH(left + step * i, bottom - ch - lift * ch, cw, ch);
  }

  /// The topmost card at [p], or null.
  int? hit(Offset p, double reveal, {int? under}) {
    for (var i = count - 1; i >= 0; i--) {
      if (rect(i, reveal, under: under).contains(p)) return i;
    }
    return null;
  }
}

/// A hand of cards lying face down in the owner's apron (specs/table.md 4.4). Holding a finger on it shows the
/// faces small by the owner's edge until the finger lifts; while shown another finger's tap, or dragging the held
/// card away from the owner, plays a card through [onPlay] (the game decides whether it is legal).
///
/// Pass only what `view(state, seat)` gives the owner: [paintFace] is called only while the hand is shown.
class PeekHand extends StatelessWidget {
  const PeekHand({
    super.key,
    required this.seat,
    required this.mode,
    required this.tuning,
    required this.count,
    required this.paintFace,
    required this.paintBack,
    this.selected = const {},
    this.onPlay,
    this.onPeek,
    this.turned = false,
    this.enabled = true,
  });

  /// The physical seat that owns the hand.
  final Seat seat;
  final SeatMode mode;

  /// `setup.tuning.table.peek`.
  final TuningTablePeek tuning;
  final int count;
  final PeekPaint paintFace, paintBack;

  /// Cards the game marks (raised, outlined).
  final Set<int> selected;
  final ValueChanged<int>? onPlay;
  final ValueChanged<bool>? onPeek;

  /// Turn for seat B when not inside an [Apron]; see [peekTurned].
  final bool turned;
  final bool enabled;

  @override
  Widget build(BuildContext context) => PeekSurface(
    seat: seat,
    mode: mode,
    tuning: tuning,
    turned: turned,
    enabled: enabled,
    onPlay: onPlay,
    onPeek: onPeek,
    hitAt: (p, size, reveal) => PeekHandLayout(size, count, tuning, selected: selected).hit(p, reveal),
    paint: _paint,
  );

  void _paint(Canvas canvas, Size size, double reveal, int? under) {
    final layout = PeekHandLayout(size, count, tuning, selected: selected);
    final face = reveal >= 0.5;
    // Flip: the card narrows to an edge, then widens with the other side up.
    final widthScale = (1 - 2 * reveal).abs();
    final outline = Paint()
      ..color = const Color(Tokens.colorPeekSelected)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, size.height * 0.03);
    for (var i = 0; i < count; i++) {
      final r = layout.rect(i, reveal, under: under);
      final rect = Rect.fromCenter(center: r.center, width: r.width * widthScale, height: r.height);
      if (rect.width < 0.5) continue;
      if (face) {
        paintFace(canvas, rect, i);
      } else {
        paintBack(canvas, rect, i);
      }
      if (selected.contains(i)) {
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide * 0.1)), outline);
      }
    }
  }
}
