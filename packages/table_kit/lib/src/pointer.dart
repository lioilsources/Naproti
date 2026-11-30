import 'package:flutter/widgets.dart';
import 'package:table_api/table_api.dart';

import 'geometry.dart';

/// A pointer event routed to a seat, in table-local flat coordinates (seat A frame).
class SeatPointer {
  const SeatPointer({required this.seat, required this.pointer, required this.local, required this.phase});

  final Seat seat;
  final int pointer;

  /// Position in the table box, before un-tilting (the game maps it with `TableProjection.toBoard`).
  final Offset local;
  final PointerPhase phase;
}

enum PointerPhase { down, move, up, cancel }

/// Who may touch the table now (specs/table.md 4.3).
sealed class TableTouch {
  const TableTouch();
}

/// Turn-based: only the seat to move; null = nobody (pause, swing, AI thinking).
class TurnTouch extends TableTouch {
  const TurnTouch(this.seat);
  final Seat? seat;
}

/// Simultaneous and realtime: a finger belongs to the half where it started and is clipped to it.
/// [halfOf] maps a table-local point to the seat owning that half.
class HalfTouch extends TableTouch {
  const HalfTouch(this.halfOf);
  final Seat Function(Offset local) halfOf;
}

/// Many fingers at once on raw pointer events (`Listener`, not `GestureDetector`).
/// Aprons take touches only inside their band; the table follows [touch].
class SeatPointerRouter extends StatefulWidget {
  const SeatPointerRouter({super.key, required this.layout, required this.touch, required this.onTable, this.child});

  final TableLayout layout;
  final TableTouch Function() touch;
  final void Function(SeatPointer p) onTable;
  final Widget? child;

  @override
  State<SeatPointerRouter> createState() => _SeatPointerRouterState();
}

class _SeatPointerRouterState extends State<SeatPointerRouter> {
  /// Pointer id → owning seat (table pointers only; aprons use their own widgets).
  final Map<int, Seat> _owner = {};

  Offset _local(Offset global) => global - widget.layout.table.topLeft;

  void _down(PointerDownEvent e) {
    final table = widget.layout.table;
    if (!table.contains(e.localPosition)) return;
    final local = _local(e.localPosition);
    final seat = switch (widget.touch()) {
      TurnTouch(:final seat) => seat,
      HalfTouch(:final halfOf) => halfOf(local),
    };
    if (seat == null) return;
    _owner[e.pointer] = seat;
    widget.onTable(SeatPointer(seat: seat, pointer: e.pointer, local: local, phase: PointerPhase.down));
  }

  void _move(PointerMoveEvent e) {
    final seat = _owner[e.pointer];
    if (seat == null) return;
    var local = _local(e.localPosition);
    final t = widget.touch();
    if (t is HalfTouch) local = _clip(local, seat, t);
    widget.onTable(SeatPointer(seat: seat, pointer: e.pointer, local: local, phase: PointerPhase.move));
  }

  /// Keeps a finger inside its own half (4.3) by stepping back along the move until the half matches.
  Offset _clip(Offset local, Seat seat, HalfTouch t) {
    final s = widget.layout.table.size;
    var p = Offset(local.dx.clamp(0, s.width), local.dy.clamp(0, s.height));
    for (var i = 0; i < 24 && t.halfOf(p) != seat; i++) {
      p = Offset(p.dx, p.dy + (seat == Seat.a ? 1 : -1) * s.height / 48);
    }
    return p;
  }

  void _end(PointerEvent e, PointerPhase phase) {
    final seat = _owner.remove(e.pointer);
    if (seat == null) return;
    widget.onTable(SeatPointer(seat: seat, pointer: e.pointer, local: _local(e.localPosition), phase: phase));
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: (e) => _end(e, PointerPhase.up),
    onPointerCancel: (e) => _end(e, PointerPhase.cancel),
    child: widget.child,
  );
}
