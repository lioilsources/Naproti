import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_domino/tg_domino.dart';

import 'game_test.dart' show handBoxA, screen;

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/domino/tutorial.yaml works on the real rules', () {
    final rules = DominoRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('domino', tutorials['domino']!, DominoTutorial(rules, s0.config), s0), isEmpty);
  });

  testWidgets('tutorial (open tiles): play the fitting tile, the draw comes by itself, skip starts the game', (
    tester,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late DominoState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DominoGame(setup: setup, onExit: () {}, junior: true, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.dominoT1)), findsOneWidget);
    expect(state.line.length, 2); // the guide's demo
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.dominoT2)), findsOneWidget);
    // Hand of A sorted by id: [0,0] [1,3] [4,4] [2,5]; only [1,3] fits.
    final box = handBoxA();
    await tester.tapAt(box.topLeft + OpenHand.slot(box.size, 4, 2).center); // [4,4]: does not fit
    await tester.pump();
    expect(state.line.length, 2);
    await tester.tapAt(box.topLeft + OpenHand.slot(box.size, 4, 1).center);
    await tester.pump();
    expect(state.line.first, (1, 3));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.dominoT3)), findsOneWidget);
    for (var i = 0; i < defaultTuning.games.domino.autoMs ~/ 100 + 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.dominoT4)), findsOneWidget);
    expect(state.hands[Seat.a]!.length, 3); // drew [2,4]
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.dominoT4)), findsNothing);
    expect(state.line, isEmpty); // a fresh deal
    expect(state.hands[Seat.a]!.length, defaultTuning.games.domino.hand);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
