import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

void main() {
  testWidgets('a two-line notice fits a low apron', (tester) async {
    for (final height in [64.0, 72.0, 80.0, 96.0]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 440,
              height: height,
              child: const Apron(
                turned: false,
                buttonDp: 48,
                data: ApronData(
                  seat: Seat.a,
                  team: 0,
                  score: '0',
                  toMove: true,
                  notice: 'Put a finger on your ball, pull back and let go.',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'height $height');
      final apron = tester.getRect(find.byType(Apron));
      final notice = tester.getRect(find.textContaining('Put a finger'));
      expect(notice.bottom, lessThanOrEqualTo(apron.bottom), reason: 'height $height');
      expect(notice.width, greaterThan(0));
    }
  });
}
