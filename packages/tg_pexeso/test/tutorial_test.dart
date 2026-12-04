import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pexeso/tg_pexeso.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/pexeso/tutorial.yaml works on the real rules', () {
    final rules = PexesoRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('pexeso', tutorials['pexeso']!, PexesoTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 3 wants the remembered pair: another card is refused', () {
    final rules = PexesoRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['pexeso']!, PexesoTutorial(rules, s0.config), s0);
    while (run.index < 2) {
      run.next();
    }
    expect(run.tryMove(const PexesoAction(Seat.a, 0)), isFalse);
    expect(run.tryMove(const PexesoAction(Seat.a, 1)), isTrue);
    expect(run.state.pairsA, 2);
    expect(run.state.turn, Seat.a); // a pair: play again
  });

  testWidgets('the tutorial starts on its small table and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PexesoState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PexesoGame(setup: setup, onExit: () {}, size: (4, 4), onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.pexesoT1)), findsOneWidget);
    expect(state.cards.length, 8);
    expect(state.pairsA, 1); // the demo found the pair
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.pexesoT1)), findsNothing);
    expect(state.cards.length, 16); // the real game on the asked size
    expect(state.flips, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
