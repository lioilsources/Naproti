import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';

/// Rule cards for parents (NAPROTI_PLAN 8.1, plans/M5_PRUVODCI.md M5-S7): at most three short cards per game,
/// i18n keys `<id>_rule_<n>` (game ids are single lowercase words, so the key is `<id>Rule<n>`).
class RulesScreen extends StatelessWidget {
  const RulesScreen({required this.game, required this.locale, required this.onBack, this.onLesson, super.key});

  final GameId game;
  final String locale;
  final VoidCallback onBack;

  /// Plays the guide's lesson again (specs/meta.md, Pravidla a lekce); null hides the button.
  final VoidCallback? onLesson;

  /// The card keys of [game], in order; empty if it has none.
  static List<MessageKey> cards(GameId game) {
    final names = {for (final k in MessageKey.values) k.name: k};
    return [for (var n = 1; n <= 3; n++) ?names['${game.id}Rule$n']];
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final keys = cards(game);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(Tokens.spaceMd, pad.top + Tokens.spaceMd, Tokens.spaceMd, pad.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(locale, MessageKey.values.byName('game${game.id[0].toUpperCase()}${game.id.substring(1)}')),
              style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < keys.length; i++) ...[
                    Container(
                      padding: const EdgeInsets.all(Tokens.spaceMd),
                      decoration: BoxDecoration(
                        color: const Color(Tokens.colorUiApron),
                        borderRadius: BorderRadius.circular(Tokens.radiusMd),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}',
                            style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(width: Tokens.spaceMd),
                          Expanded(child: Text(tr(locale, keys[i]))),
                        ],
                      ),
                    ),
                    const SizedBox(height: Tokens.spaceSm),
                  ],
                ],
              ),
            ),
            if (onLesson != null) ...[
              _button(const ValueKey('rules-lesson'), MessageKey.rulesLesson, onLesson!, strong: true),
              const SizedBox(height: Tokens.spaceSm),
            ],
            _button(const ValueKey('rules-back'), MessageKey.galleryBack, onBack),
            const SizedBox(height: Tokens.spaceMd),
          ],
        ),
      ),
    );
  }

  Widget _button(Key key, MessageKey label, VoidCallback onTap, {bool strong = false}) => GestureDetector(
    key: key,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color(strong ? Tokens.colorUiButtonStrong : Tokens.colorUiButton),
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
      ),
      child: Text(
        tr(locale, label),
        style: TextStyle(color: Color(strong ? Tokens.colorUiBackground : Tokens.colorUiText)),
      ),
    ),
  );
}
