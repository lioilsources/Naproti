import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_kit/table_kit.dart';

/// The guide speaking (8.1, 8.3, 8.5): a portrait (L0 by code until the guide art comes) and a speech bubble with the
/// text of [say]. Each new [say] is spoken through [sound]: the recorded line, or babble in [voice] without one.
/// [onNext] and [onSkip] show glyph buttons; without them the bubble only talks.
class GuideSay extends StatefulWidget {
  const GuideSay({
    super.key,
    required this.say,
    required this.locale,
    required this.buttonDp,
    this.sound = const SilentSound(),
    this.voice = '',
    this.onNext,
    this.onSkip,
  });

  final MessageKey say;
  final String locale;
  final double buttonDp;
  final TableSound sound;

  /// Babble voice of the guide (`tuning.yaml` → `sound.voices.guide` unless the pack says otherwise).
  final String voice;
  final VoidCallback? onNext, onSkip;

  @override
  State<GuideSay> createState() => _GuideSayState();
}

class _GuideSayState extends State<GuideSay> {
  @override
  void initState() {
    super.initState();
    widget.sound.speak(widget.say.key, widget.voice);
  }

  @override
  void didUpdateWidget(GuideSay old) {
    super.didUpdateWidget(old);
    if (old.say != widget.say) widget.sound.speak(widget.say.key, widget.voice);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Padding(
      padding: const EdgeInsets.all(Tokens.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: w.buttonDp * 1.3,
            height: w.buttonDp * 1.3,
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
                tr(w.locale, w.say),
                style: const TextStyle(color: Color(Tokens.colorUiBackground), fontSize: Tokens.fontMd),
              ),
            ),
          ),
          if (w.onNext != null) ...[
            const SizedBox(width: Tokens.spaceSm),
            GlyphButton(glyph: Glyph.play, size: w.buttonDp, onTap: w.onNext, strong: true),
          ],
          if (w.onSkip != null) ...[
            const SizedBox(width: Tokens.spaceSm),
            GlyphButton(glyph: Glyph.no, size: w.buttonDp, onTap: w.onSkip),
          ],
        ],
      ),
    );
  }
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
