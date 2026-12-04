import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_prebijena/tg_prebijena.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/prebijena/tutorial.yaml works on the real rules', () {
    final rules = PrebijenaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('prebijena', tutorials['prebijena']!, PrebijenaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the lesson shows a plain battle, then a war that seat A wins', () {
    final rules = PrebijenaRules();
    final s0 = rules.init(const {'ranks': 5}, 1); // also with the junior deck
    final run = TutorialRun(tutorials['prebijena']!, PrebijenaTutorial(rules, s0.config), s0);
    run.playDemo();
    run.next();
    expect(run.tryMove(const PrebijenaAction(Seat.a)), isTrue);
    expect(run.state.lastWinner, Seat.a);
    run.next();
    run.playDemo();
    run.next();
    expect(run.tryMove(const PrebijenaAction(Seat.a)), isTrue);
    expect(run.state.atWar, isTrue);
    run.next();
    run.playDemo();
    expect(run.tryMove(const PrebijenaAction(Seat.a)), isTrue);
    expect(run.state.lastWinner, Seat.a);
    expect(run.state.last[Seat.a]!.length, 2); // the war
  });

  testWidgets('the tutorial starts and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PrebijenaState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PrebijenaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.prebijenaT1)), findsOneWidget);
    expect(state.table[Seat.b]!.single, [10]); // the guide's demo flip
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.prebijenaT1)), findsNothing);
    expect(state.flips, 0);
    expect(state.cardsOf(Seat.a) + state.cardsOf(Seat.b), state.config.cards);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
