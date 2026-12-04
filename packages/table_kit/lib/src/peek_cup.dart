import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'peek.dart';
import 'setup.dart';

/// A cup turned over the owner's dice in their apron (specs/table.md 4.4). Holding a finger on it lifts the cup
/// slightly towards the owner and shows the dice small by the owner's edge until the finger lifts.
///
/// Pass only what `view(state, seat)` gives the owner: [paintDie] is called only while the cup is lifted, and
/// draws die [index] (type and value from the view, e.g. with `dice_kit`'s `DicePainter`) into its square.
class PeekCup extends StatelessWidget {
  const PeekCup({
    super.key,
    required this.seat,
    required this.mode,
    required this.tuning,
    required this.count,
    required this.paintDie,
    this.onPeek,
    this.turned = false,
    this.enabled = true,
  });

  /// The physical seat that owns the cup.
  final Seat seat;
  final SeatMode mode;

  /// `setup.tuning.table.peek`.
  final TuningTablePeek tuning;
  final int count;
  final PeekPaint paintDie;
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
    onPeek: onPeek,
    paint: _paint,
  );

  /// The square of die [i] when fully shown, in the owner's frame.
  static Rect dieRect(Size size, int count, int i, TuningTablePeek tuning) {
    final side = size.height * tuning.cupShare * tuning.revealScale / 2;
    final gap = side * 0.15;
    final left = (size.width - count * side - (count - 1) * gap) / 2;
    final bottom = size.height * (1 - tuning.edgeInset);
    return Rect.fromLTWH(left + i * (side + gap), bottom - side, side, side);
  }

  void _paint(Canvas canvas, Size size, double reveal, int? under) {
    final h = size.height, cupH = h * tuning.cupShare, cupW = cupH * 1.1;
    final rest = Rect.fromCenter(center: size.center(Offset.zero), width: cupW, height: cupH);
    // Shadow where the cup stands.
    canvas.drawOval(
      Rect.fromCenter(center: rest.bottomCenter, width: cupW * 1.05, height: cupH * 0.18),
      Paint()..color = Color(Tokens.colorPeekShadow).withValues(alpha: Color(Tokens.colorPeekShadow).a * (1 - reveal)),
    );
    if (reveal > 0) {
      for (var i = 0; i < count; i++) {
        final r = dieRect(size, count, i, tuning);
        paintDie(canvas, Rect.fromCenter(center: r.center, width: r.width * reveal, height: r.height * reveal), i);
      }
    }
    // The cup rises and tips its mouth towards the owner (the bottom edge).
    final lift = cupH * tuning.cupLift * reveal;
    final top = rest.top - lift, bottom = rest.bottom - lift;
    final tip = cupW * 0.12 * reveal;
    final mouthL = rest.left - tip, mouthR = rest.right + tip;
    final topInset = cupW * 0.18;
    final body = Path()
      ..moveTo(rest.left + topInset, top)
      ..lineTo(rest.right - topInset, top)
      ..lineTo(mouthR, bottom)
      ..lineTo(mouthL, bottom)
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(Tokens.colorPeekCup));
    final rimH = cupH * 0.16;
    canvas.drawRect(
      Rect.fromLTRB(mouthL, bottom - rimH, mouthR, bottom),
      Paint()..color = const Color(Tokens.colorPeekCupRim),
    );
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(Tokens.colorPeekCupEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cupH * 0.04,
    );
  }
}
