import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// Attributions the bundled packs require (licences with attribution, e.g. CC BY; specs/art-delivery.md, Licence).
class CreditsScreen extends StatelessWidget {
  const CreditsScreen({required this.locale, required this.onBack, super.key});

  final String locale;
  final VoidCallback onBack;

  /// The i18n keys shown, one paragraph each.
  static const lines = [MessageKey.creditsVoice];

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(Tokens.spaceMd, pad.top + Tokens.spaceMd, Tokens.spaceMd, pad.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(locale, MessageKey.galleryCredits),
              style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.spaceMd),
            for (final k in lines) ...[Text(tr(locale, k)), const SizedBox(height: Tokens.spaceSm)],
            const Spacer(),
            GestureDetector(
              onTap: onBack,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(Tokens.colorUiButton),
                  borderRadius: BorderRadius.circular(Tokens.radiusMd),
                ),
                child: Text(tr(locale, MessageKey.galleryBack)),
              ),
            ),
            const SizedBox(height: Tokens.spaceMd),
          ],
        ),
      ),
    );
  }
}
