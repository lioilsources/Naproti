import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/credits.dart';

void main() {
  testWidgets('credits name the CC BY voice author in every language', (tester) async {
    for (final locale in ['cs', 'en']) {
      var back = false;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CreditsScreen(locale: locale, onBack: () => back = true),
        ),
      );
      expect(find.textContaining('ondrazarici'), findsOneWidget, reason: locale);
      expect(find.textContaining('CC BY 4.0'), findsOneWidget, reason: locale);
      await tester.tap(find.byType(GestureDetector));
      expect(back, isTrue);
    }
  });
}
