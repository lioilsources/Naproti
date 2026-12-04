import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'tile_paint.dart';

/// Tile width / height in a hand.
const dominoAspect = 0.5;

/// Paints hand tile [id] (−1 = back) upright in [r] (a card rect of `PeekHand` or a slot of [OpenHand]).
/// In a `PeekHand` card of [cardAspect] the tile keeps its share of the card width, which narrows while flipping.
void paintHandTile(DominoPainter painter, Canvas canvas, Rect r, int id, {double? cardAspect}) {
  final h = r.height;
  final w = cardAspect == null ? math.min(r.width, h * dominoAspect) : r.width * dominoAspect / cardAspect;
  final t = Rect.fromCenter(center: r.center, width: w, height: h);
  if (id < 0) {
    painter.back(canvas, t);
    return;
  }
  final (lo, hi) = dominoTile(id);
  painter.face(canvas, t, lo, hi);
}

/// A hand lying face up in the owner's apron band (junior `open`, or the end of a round); a tap plays a tile.
/// Touch through [SeatPointerRouter] in the owner's frame (the band is already turned with the apron).
class OpenHand extends StatelessWidget {
  const OpenHand({
    super.key,
    required this.seat,
    required this.tiles,
    required this.painter,
    this.selected,
    this.onTap,
  });

  final Seat seat;
  final List<int> tiles;
  final DominoPainter painter;
  final int? selected;
  final ValueChanged<int>? onTap;

  static Rect slot(Size size, int count, int i, {bool lifted = false}) {
    final h = size.height * 0.7;
    final w = h * dominoAspect;
    final step = count <= 1 ? 0.0 : math.max(0.0, math.min(w * 1.12, (size.width - w) / (count - 1)));
    final left = (size.width - w - step * (count - 1)) / 2;
    final top = (size.height - h) / 2 - (lifted ? h * 0.15 : 0);
    return Rect.fromLTWH(left + step * i, top, w, h);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final size = c.biggest;
      return SeatPointerRouter(
        layout: TableLayout(apronA: Rect.zero, apronB: Rect.zero, table: Offset.zero & size, size: size),
        touch: () => TurnTouch(onTap == null ? null : seat),
        onTable: (p) {
          if (p.phase != PointerPhase.down) return;
          for (var i = tiles.length - 1; i >= 0; i--) {
            if (slot(size, tiles.length, i, lifted: i == selected).contains(p.local)) {
              onTap!(i);
              return;
            }
          }
        },
        child: CustomPaint(size: size, painter: _OpenHandPainter(this)),
      );
    },
  );
}

class _OpenHandPainter extends CustomPainter {
  _OpenHandPainter(this.h);

  final OpenHand h;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < h.tiles.length; i++) {
      paintHandTile(h.painter, canvas, OpenHand.slot(size, h.tiles.length, i, lifted: i == h.selected), h.tiles[i]);
    }
  }

  @override
  bool shouldRepaint(_OpenHandPainter old) => true;
}
