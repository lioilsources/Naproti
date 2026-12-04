import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/rules.dart';
import 'package:shared_gen/shared_gen.dart';

void main() {
  test('every game has three rule cards with text in cs and en (M5-S7)', () {
    for (final g in GameId.values) {
      final cards = RulesScreen.cards(g);
      expect(cards, hasLength(3), reason: g.id);
      for (final locale in ['cs', 'en']) {
        for (final k in cards) {
          final text = tr(locale, k);
          expect(text.trim(), isNotEmpty, reason: '$locale ${k.name}');
          expect(text.length, lessThanOrEqualTo(220), reason: '$locale ${k.name}');
        }
      }
    }
  });

  testWidgets('the rules screen shows the cards and goes back', (tester) async {
    var back = false;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RulesScreen(game: GameId.dama, locale: 'cs', onBack: () => back = true),
        ),
      ),
    );
    for (final k in RulesScreen.cards(GameId.dama)) {
      expect(find.text(tr('cs', k)), findsOneWidget);
    }
    await tester.tap(find.text(tr('cs', MessageKey.galleryBack)));
    expect(back, isTrue);
  });
}
