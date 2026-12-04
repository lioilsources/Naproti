import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart' show Seat;
import 'package:table_kit/table_kit.dart';

/// "Fér hra" of one seat (8.4) without reading: scales, an arrow to the seat (down = bottom, up = top) and
/// [levels] dots, [level] of them filled.
class FairChip extends StatelessWidget {
  const FairChip({super.key, required this.seat, required this.level, required this.levels, required this.onTap});

  final Seat seat;
  final int level, levels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      key: ValueKey('fair-${seat.id}'),
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceMd, vertical: Tokens.spaceSm),
      decoration: BoxDecoration(
        color: Color(level > 0 ? Tokens.colorUiApronActive : Tokens.colorUiButton),
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CustomPaint(painter: GlyphPainter(Glyph.fair, Color(Tokens.colorUiText))),
          ),
          SizedBox(
            width: 16 + 14.0 * levels,
            height: 24,
            child: CustomPaint(painter: _FairDots(seat, level, levels)),
          ),
        ],
      ),
    ),
  );
}

class _FairDots extends CustomPainter {
  _FairDots(this.seat, this.level, this.levels);

  final Seat seat;
  final int level, levels;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = const Color(Tokens.colorUiText);
    final h = size.height;
    final down = seat == Seat.a;
    canvas.drawPath(
      Path()..addPolygon(
        down
            ? [Offset(2, h * .3), Offset(12, h * .3), Offset(7, h * .75)]
            : [Offset(2, h * .7), Offset(12, h * .7), Offset(7, h * .25)],
        true,
      ),
      ink,
    );
    for (var i = 0; i < levels; i++) {
      final c = Offset(23 + 14.0 * i, h / 2);
      if (i < level) {
        canvas.drawCircle(c, 5, Paint()..color = const Color(Tokens.colorUiAccent));
      } else {
        canvas.drawCircle(c, 5, Paint()..color = const Color(Tokens.colorUiDisabled));
      }
    }
  }

  @override
  bool shouldRepaint(_FairDots old) => old.level != level || old.seat != seat;
}
