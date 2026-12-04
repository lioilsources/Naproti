import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kvarteto/tg_kvarteto.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/kvarteto/tutorial.yaml works on the real rules', () {
    final rules = KvartetoRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('kvarteto', tutorials['kvarteto']!, KvartetoTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 2: the missing card completes the quartet and it goes down', () {
    final rules = KvartetoRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['kvarteto']!, KvartetoTutorial(rules, s0.config), s0);
    run.next();
    expect(run.tryMove(const KvartetoAction(Seat.a, 4)), isFalse); // legal, but another quartet
    expect(run.tryMove(const KvartetoAction(Seat.a, 3)), isTrue);
    expect(run.state.laidA, [0]);
    expect(run.state.turn, Seat.a);
  });

  testWidgets('the tutorial starts and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KvartetoState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KvartetoGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.kvartetoT1)), findsOneWidget);
    expect(state.config.quartets, 3);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.kvartetoT1)), findsNothing);
    expect(state.config.quartets, defaultTuning.games.kvarteto.quartets);
    expect(state.asks, isEmpty);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
