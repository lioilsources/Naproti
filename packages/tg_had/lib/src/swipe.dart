import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

/// Swipes of many fingers at once (specs/games/had.md, Naproti). A finger turns the snake each time it has
/// travelled [minDp] since the last turn; the direction follows the longer axis of that travel.
class SwipeTracker {
  SwipeTracker(this.minDp);

  final double minDp;
  final Map<int, Offset> _from = {};

  /// Feeds one pointer event; returns a direction in seat A coordinates (0 up, 1 right, 2 down, 3 left) or null.
  /// [view] is the seat whose frame [p] is in: a point seen by B is turned by `SeatTransform` into A's frame.
  int? feed(int pointer, Offset p, PointerPhase phase, Seat view) {
    if (phase == PointerPhase.up || phase == PointerPhase.cancel) {
      _from.remove(pointer);
      return null;
    }
    final from = _from[pointer];
    if (phase == PointerPhase.down || from == null) {
      _from[pointer] = p;
      return null;
    }
    const t = SeatTransform(Size.zero);
    final d = t.map(p, view) - t.map(from, view);
    if (d.distance < minDp) return null;
    _from[pointer] = p;
    return d.dx.abs() > d.dy.abs() ? (d.dx > 0 ? 1 : 3) : (d.dy < 0 ? 0 : 2);
  }

  void clear() => _from.clear();
}

/// The swipe pad in a player's apron: raw pointer events in the apron's own (possibly turned) frame.
class SwipePad extends StatelessWidget {
  const SwipePad({super.key, required this.onPointer});

  final void Function(int pointer, Offset local, PointerPhase phase) onPointer;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => onPointer(e.pointer, e.localPosition, PointerPhase.down),
    onPointerMove: (e) => onPointer(e.pointer, e.localPosition, PointerPhase.move),
    onPointerUp: (e) => onPointer(e.pointer, e.localPosition, PointerPhase.up),
    onPointerCancel: (e) => onPointer(e.pointer, e.localPosition, PointerPhase.cancel),
    child: const CustomPaint(painter: _PadPainter(), child: SizedBox.expand()),
  );
}

/// Four arrows around a dot: "swipe here".
class _PadPainter extends CustomPainter {
  const _PadPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) * 0.42;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: size.width, height: size.height),
        Radius.circular(r / 2),
      ),
      Paint()..color = const Color(Tokens.colorUiButton),
    );
    final ink = Paint()..color = const Color(Tokens.colorUiTextMuted);
    canvas.drawCircle(c, r * 0.16, ink);
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 2;
      final dir = Offset(math.sin(a), -math.cos(a));
      final side = Offset(-dir.dy, dir.dx);
      final tip = c + dir * r;
      final base = c + dir * (r * 0.55);
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((base + side * r * 0.28).dx, (base + side * r * 0.28).dy)
          ..lineTo((base - side * r * 0.28).dx, (base - side * r * 0.28).dy)
          ..close(),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => false;
}
