import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';

import 'glyphs.dart';

/// The game's guide for everything under the table (specs/guides.md): `TableShell.shellStack` puts it above the
/// table and the aprons, so [GuideSay], the guide's apron portrait and comment bubbles show the right animal and
/// speak with its voice.
class GuideScope extends InheritedWidget {
  const GuideScope({super.key, required this.guide, required this.voice, this.art, required super.child});

  final Guide guide;

  /// Babble voice of the guide (`tuning.yaml` → `guides.voices`).
  final String voice;

  /// The guide's pack-guides still, or null for the L0 drawing.
  final ui.Image? art;

  static GuideScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<GuideScope>();

  @override
  bool updateShouldNotify(GuideScope old) => old.guide != guide || old.voice != voice || old.art != art;
}

/// The portrait of the guide in [GuideScope] (Sova without one).
class ScopedGuideAvatar extends StatelessWidget {
  const ScopedGuideAvatar({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scope = GuideScope.maybeOf(context);
    return GuideAvatar(guide: scope?.guide.id ?? GuideId.sova, size: size, art: scope?.art);
  }
}

/// The guide speaking (8.1, 8.3, 8.5): its portrait and a speech bubble with the text of [say]. Each new [say] is
/// spoken through [sound]: the recorded line, or babble in [voice] without one. An empty [voice] means the voice
/// of the guide in [GuideScope]. [onNext] and [onSkip] show glyph buttons; without them the bubble only talks.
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
  final String voice;
  final VoidCallback? onNext, onSkip;

  @override
  State<GuideSay> createState() => _GuideSayState();
}

class _GuideSayState extends State<GuideSay> {
  MessageKey? _said;

  String get _voice => widget.voice.isNotEmpty ? widget.voice : (GuideScope.maybeOf(context)?.voice ?? '');

  void _speak() {
    if (_said == widget.say) return;
    _said = widget.say;
    widget.sound.speak(widget.say.key, _voice);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speak();
  }

  @override
  void didUpdateWidget(GuideSay old) {
    super.didUpdateWidget(old);
    _speak();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Padding(
      padding: const EdgeInsets.all(Tokens.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ScopedGuideAvatar(size: w.buttonDp * 1.3),
          const SizedBox(width: Tokens.spaceSm),
          Expanded(child: GuideBubble(text: tr(w.locale, w.say))),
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

/// The guide's speech bubble.
class GuideBubble extends StatelessWidget {
  const GuideBubble({super.key, required this.text, this.maxLines});

  final String text;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Tokens.spaceMd),
    decoration: BoxDecoration(
      color: const Color(Tokens.colorGuideBubble),
      borderRadius: BorderRadius.circular(Tokens.radiusMd),
    ),
    child: Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: const TextStyle(color: Color(Tokens.colorGuideBubbleInk), fontSize: Tokens.fontMd),
    ),
  );
}

/// A guide comment shown for a moment at one seat's edge of the table (8.3): portrait and bubble, never touchable.
class GuideCommentBubble extends StatelessWidget {
  const GuideCommentBubble({super.key, required this.text, required this.turned, required this.buttonDp});

  final String text;
  final bool turned;
  final double buttonDp;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.all(Tokens.spaceSm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScopedGuideAvatar(size: buttonDp),
          const SizedBox(width: Tokens.spaceSm),
          Flexible(child: GuideBubble(text: text, maxLines: 2)),
        ],
      ),
    );
    return IgnorePointer(child: turned ? RotatedBox(quarterTurns: 2, child: body) : body);
  }
}
