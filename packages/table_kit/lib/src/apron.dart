import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'glyphs.dart';
import 'guide_say.dart';

/// What one apron shows (specs/table.md 4.1), left to right from its player's view.
class ApronData {
  const ApronData({
    required this.seat,
    required this.team,
    required this.score,
    required this.toMove,
    this.hand,
    this.hintsLeft,
    this.onHint,
    this.onUndo,
    this.onPause,
    this.notice,
    this.guide = false,
  });

  final Seat seat;

  /// Team colour index 0 (light) or 1 (dark); the avatar is a placeholder in it (L0).
  final int team;
  final String score;
  final bool toMove;

  /// Hand, supply or captured pieces.
  final Widget? hand;
  final int? hintsLeft;
  final VoidCallback? onHint, onUndo, onPause;

  /// A short text line (must capture, your turn), already translated.
  final String? notice;

  /// The seat is played by the guide (solo): its portrait, no buttons.
  final bool guide;
}

/// One apron band; [turned] rotates it 180° for seat B (never in `loutky`).
class Apron extends StatelessWidget {
  const Apron({super.key, required this.data, required this.turned, required this.buttonDp, this.overlay});

  final ApronData data;
  final bool turned;
  final double buttonDp;

  /// Shown over the apron (undo confirmation, result).
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final teamColor = Color(d.team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB);
    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      color: Color(d.toMove ? Tokens.colorUiApronActive : Tokens.colorUiApron),
      padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceMd, vertical: Tokens.spaceSm),
      child: Row(
        children: [
          AnimatedScale(
            scale: d.toMove ? 1.12 : 1,
            duration: const Duration(milliseconds: 250),
            child: d.guide
                // The guide plays this seat (solo): its portrait instead of the team avatar (8).
                ? ScopedGuideAvatar(size: buttonDp)
                : Container(
                    width: buttonDp,
                    height: buttonDp,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: teamColor,
                      border: Border.all(color: Color(d.toMove ? Tokens.colorUiAccent : Tokens.colorUiApron), width: 4),
                    ),
                  ),
          ),
          const SizedBox(width: Tokens.spaceSm),
          Expanded(
            flex: 3,
            // A two-line notice may be taller than a low apron: the texts shrink, never overflow.
            child: LayoutBuilder(
              builder: (context, box) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.score,
                        style: const TextStyle(
                          color: Color(Tokens.colorUiText),
                          fontSize: Tokens.fontLg,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (d.notice != null)
                        Text(
                          d.notice!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(Tokens.colorUiAccent), fontSize: Tokens.fontSm),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Tokens.spaceSm),
          if (d.hand != null) Expanded(flex: 2, child: d.hand!),
          if (!d.guide) ...[
            if (d.onHint != null || d.hintsLeft != null)
              GlyphButton(glyph: Glyph.hint, size: buttonDp, onTap: d.onHint, badge: d.hintsLeft),
            const SizedBox(width: Tokens.spaceSm),
            GlyphButton(glyph: Glyph.undo, size: buttonDp, onTap: d.onUndo),
            const SizedBox(width: Tokens.spaceSm),
            GlyphButton(glyph: Glyph.pause, size: buttonDp, onTap: d.onPause),
          ],
        ],
      ),
    );
    if (overlay != null) {
      body = Stack(
        children: [
          body,
          Positioned.fill(child: overlay!),
        ],
      );
    }
    return turned ? RotatedBox(quarterTurns: 2, child: body) : body;
  }
}

/// A yes / no question in one apron (undo confirmation, 4.3).
class ApronQuestion extends StatelessWidget {
  const ApronQuestion({super.key, required this.text, required this.onYes, required this.onNo, required this.buttonDp});

  final String text;
  final VoidCallback onYes, onNo;
  final double buttonDp;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(Tokens.colorUiScrim),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            text,
            style: const TextStyle(color: Color(Tokens.colorUiText), fontSize: Tokens.fontMd),
          ),
        ),
        const SizedBox(width: Tokens.spaceMd),
        GlyphButton(glyph: Glyph.yes, size: buttonDp, onTap: onYes, strong: true),
        const SizedBox(width: Tokens.spaceSm),
        GlyphButton(glyph: Glyph.no, size: buttonDp, onTap: onNo),
      ],
    ),
  );
}
