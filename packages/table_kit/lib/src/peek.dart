import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'geometry.dart';
import 'glyphs.dart';
import 'pointer.dart';
import 'setup.dart';

/// Paints item [index] (a card face or back, a die) into [rect], in the owner's frame.
typedef PeekPaint = void Function(Canvas canvas, Rect rect, int index);

/// Whether [seat]'s hidden things may be peeked at in [mode] (specs/table.md 4.4, 4.5): never the guide's in solo.
bool canPeek(Seat seat, SeatMode mode) => !(mode == SeatMode.solo && seat == Seat.b);

/// Whether a peek widget placed outside an (already turned) [Apron] must turn itself for [seat] (4.2).
bool peekTurned(Seat seat, SeatMode mode) => mode == SeatMode.naproti && seat == Seat.b;

/// The hold-to-peek engine of [PeekHand] and [PeekCup] (specs/table.md 4.4): raw pointers through
/// [SeatPointerRouter], the hold timer, the reveal animation and the hint glyph.
///
/// Everything is drawn and hit-tested in the owner's frame (the owner's edge at the bottom); with [turned] the
/// surface is turned for seat B by [SeatTransform]. Needs a bounded size.
class PeekSurface extends StatefulWidget {
  const PeekSurface({
    super.key,
    required this.seat,
    required this.mode,
    required this.tuning,
    required this.paint,
    this.turned = false,
    this.enabled = true,
    this.hitAt,
    this.onPlay,
    this.onPeek,
  });

  /// The physical seat that owns the hidden things.
  final Seat seat;
  final SeatMode mode;
  final TuningTablePeek tuning;

  /// Paints the surface of `size`; `reveal` runs 0 (hidden) to 1 (shown); `under` is the item under the
  /// holding finger while shown.
  final void Function(Canvas canvas, Size size, double reveal, int? under) paint;

  /// Turn by 180° (seat B outside an [Apron]); see [peekTurned].
  final bool turned;

  /// False during pause or the draw: nothing can be revealed and a reveal ends.
  final bool enabled;

  /// The item at an owner-frame point for a given reveal, or null.
  final int? Function(Offset local, Size size, double reveal)? hitAt;

  /// An item was played while shown: tapped by another finger or dragged away from the owner (once per hold).
  final ValueChanged<int>? onPlay;

  /// The reveal started (true) or ended (false).
  final ValueChanged<bool>? onPeek;

  @override
  State<PeekSurface> createState() => _PeekSurfaceState();
}

class _PeekSurfaceState extends State<PeekSurface> with TickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.tuning.revealMs),
  );
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.tuning.revealMs * 2),
  );
  Timer? _hold;
  int? _holder;
  Offset _holdAt = Offset.zero;
  bool _peeking = false, _played = false;
  int? _under;
  Offset _underAt = Offset.zero;
  final Map<int, Offset> _taps = {};
  Size _size = Size.zero;

  bool get _peekable => widget.enabled && canPeek(widget.seat, widget.mode);
  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didUpdateWidget(PeekSurface old) {
    super.didUpdateWidget(old);
    if (!_peekable) _release(inBuild: true);
  }

  @override
  void dispose() {
    _hold?.cancel();
    _reveal.dispose();
    _nudge.dispose();
    super.dispose();
  }

  int? _hit(Offset local) => widget.hitAt?.call(local, _size, 1);

  void _onPointer(SeatPointer p) {
    final local = widget.turned ? SeatTransform(_size).map(p.local, Seat.b) : p.local;
    switch (p.phase) {
      case PointerPhase.down:
        if (_holder == null) {
          _holder = p.pointer;
          _holdAt = local;
          _played = false;
          _hold = Timer(Duration(milliseconds: widget.tuning.holdMs), _show);
        } else {
          _taps[p.pointer] = local;
        }
      case PointerPhase.move:
        if (p.pointer == _holder && _peeking) _dragHeld(local);
      case PointerPhase.up:
        if (p.pointer == _holder) {
          if (!_peeking && !_still) _nudge.forward(from: 0);
          _release();
        } else {
          final start = _taps.remove(p.pointer);
          if (start != null && _peeking && (local - start).distance < widget.tuning.slopDp) _play(_hit(start));
        }
      case PointerPhase.cancel:
        if (p.pointer == _holder) {
          _release();
        } else {
          _taps.remove(p.pointer);
        }
    }
  }

  void _show() {
    if (!mounted || !_peekable || _holder == null) return;
    setState(() {
      _peeking = true;
      _under = _hit(_holdAt);
      _underAt = _holdAt;
    });
    _still ? _reveal.value = 1 : _reveal.forward();
    widget.onPeek?.call(true);
  }

  /// Hides everything; [inBuild] (from didUpdateWidget) skips setState and tells [PeekSurface.onPeek] after the frame.
  void _release({bool inBuild = false}) {
    _hold?.cancel();
    _hold = null;
    _holder = null;
    _taps.clear();
    if (!_peeking) return;
    _peeking = false;
    _under = null;
    if (!mounted) return;
    _still ? _reveal.value = 0 : _reveal.reverse();
    if (inBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onPeek?.call(false));
      return;
    }
    setState(() {});
    widget.onPeek?.call(false);
  }

  /// The held card follows the finger; dragged far enough away from the owner (up) it is played.
  void _dragHeld(Offset local) {
    final i = _hit(local);
    if (i != null) {
      if (i != _under) setState(() => _under = i);
      _underAt = local;
      return;
    }
    if (_under != null && _underAt.dy - local.dy >= widget.tuning.playDragDp) _play(_under);
  }

  void _play(int? i) {
    if (i == null || _played || widget.onPlay == null) return;
    _played = true;
    widget.onPlay!(i);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _size = c.biggest;
      return SeatPointerRouter(
        layout: TableLayout(apronA: Rect.zero, apronB: Rect.zero, table: Offset.zero & _size, size: _size),
        touch: () => TurnTouch(_peekable ? widget.seat : null),
        onTable: _onPointer,
        child: CustomPaint(size: _size, painter: _PeekPainter(this)),
      );
    },
  );
}

class _PeekPainter extends CustomPainter {
  _PeekPainter(this.s) : super(repaint: Listenable.merge([s._reveal, s._nudge]));

  final _PeekSurfaceState s;

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.widget;
    final r = s._reveal.value;
    canvas.save();
    if (w.turned) SeatTransform(size).apply(canvas, Seat.b);
    w.paint(canvas, size, r, s._peeking ? s._under : null);
    if (s._peekable && r < 1) _hint(canvas, size, 1 - r);
    canvas.restore();
  }

  /// The eye in the owner's top-right corner: hold to peek. A quick tap nudges it.
  void _hint(Canvas canvas, Size size, double opacity) {
    final side = size.height * s.widget.tuning.hintShare;
    final grow = 1 + 0.3 * math.sin(math.pi * s._nudge.value);
    final color = Color(Tokens.colorPeekHint);
    canvas.save();
    canvas.translate(size.width - side, side * 0.1);
    canvas.translate(side / 2, side / 2);
    canvas.scale(grow);
    canvas.translate(-side / 2, -side / 2);
    GlyphPainter(Glyph.peek, color.withValues(alpha: color.a * opacity)).paint(canvas, Size.square(side));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PeekPainter old) => true;
}
