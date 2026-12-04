import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'board.dart';

/// Both seats' d6 in their corners. Pips do not turn (4.2); the rolling die tumbles and lands on the face the
/// rules chose (10). The die of the seat that should roll now pulses a little.
class DiceLayer extends CustomPainter {
  DiceLayer({
    required this.view,
    required this.dice,
    required this.faces,
    required this.rolling,
    required this.rollT,
    required this.ready,
    required this.seed,
    required this.timeS,
    this.sheet,
  });

  final CloveceView view;
  final DicePainter dice;
  final Map<Seat, int> faces;
  final Seat? rolling, ready;
  final double rollT, timeS;
  final int seed;
  final SpriteSheet? sheet;

  @override
  void paint(Canvas canvas, Size size) {
    for (final seat in Seat.values) {
      final rules = view.dieAt(seat);
      final scale = view.grid.projection.depthScale(view.grid.physical(rules));
      final f = seat == rolling ? rollFrame(DieType.d6, faces[seat]!, rollT, seed: seed) : null;
      final pulse = seat == ready ? 1 + 0.06 * math.sin(timeS * 6) : 1.0;
      final side = view.cell * 1.7 * scale * pulse;
      final at = view.grid.screen(rules) - Offset(0, (f?.lift ?? 0) * side * 0.6);
      dice.paint(
        canvas,
        at,
        side,
        DieType.d6,
        f?.face ?? faces[seat]!,
        angle: f?.angle ?? 0,
        held: seat == ready,
        sheet: sheet,
      );
    }
  }

  @override
  bool shouldRepaint(DiceLayer old) => true;
}

/// The roll button in the mover's apron: a die glyph (no reading needed).
class RollButton extends StatelessWidget {
  const RollButton({super.key, required this.size, required this.label, required this.onTap});

  final double size;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RollGlyph()),
      ),
    ),
  );
}

class _RollGlyph extends CustomPainter {
  static final _dice = DicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2,
      Paint()..color = const Color(Tokens.colorUiButtonStrong),
    );
    _dice.paint(canvas, size.center(Offset.zero), size.shortestSide * 0.55, DieType.d6, 6, angle: -0.2);
  }

  @override
  bool shouldRepaint(_RollGlyph old) => false;
}
