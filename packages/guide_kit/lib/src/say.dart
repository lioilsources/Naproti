import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

/// The guide speaking (8.1, 8.3): a portrait (L0 by code until the guide art comes) and a speech bubble.
/// [onNext] and [onSkip] show glyph buttons; without them the bubble only talks.
class GuideSay extends StatelessWidget {
  const GuideSay({super.key, required this.text, required this.buttonDp, this.onNext, this.onSkip});

  final String text;
  final double buttonDp;
  final VoidCallback? onNext, onSkip;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Tokens.spaceSm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: buttonDp * 1.3,
          height: buttonDp * 1.3,
          child: CustomPaint(painter: _GuidePortrait()),
        ),
        const SizedBox(width: Tokens.spaceSm),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(Tokens.spaceMd),
            decoration: BoxDecoration(
              color: const Color(Tokens.colorUiText),
              borderRadius: BorderRadius.circular(Tokens.radiusMd),
            ),
            child: Text(
              text,
              style: const TextStyle(color: Color(Tokens.colorUiBackground), fontSize: Tokens.fontMd),
            ),
          ),
        ),
        if (onNext != null) ...[
          const SizedBox(width: Tokens.spaceSm),
          GlyphButton(glyph: Glyph.play, size: buttonDp, onTap: onNext, strong: true),
        ],
        if (onSkip != null) ...[
          const SizedBox(width: Tokens.spaceSm),
          GlyphButton(glyph: Glyph.no, size: buttonDp, onTap: onSkip),
        ],
      ],
    ),
  );
}

class _GuidePortrait extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(size.center(Offset.zero), size.width / 2, Paint()..color = const Color(Tokens.colorUiAccent));
    canvas.save();
    canvas.translate(size.width * 0.1, size.height * 0.05);
    paintL0(canvas, size.width * 0.8, 0, Role.sage);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GuidePortrait old) => false;
}
