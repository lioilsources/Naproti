import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_postreh/tg_postreh.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/postreh/tutorial.yaml works on the real rules', () {
    final rules = PostrehRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('postreh', tutorials['postreh']!, PostrehTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 2: only the shared symbol counts; the wrong demo of step 3 stops seat A', () {
    final rules = PostrehRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['postreh']!, PostrehTutorial(rules, s0.config), s0);
    run.next();
    final right = rules.answer(run.state, Seat.a);
    final wrong = rules.symbolsOf(run.state, run.state.cardA).firstWhere((s) => s != right);
    expect(run.tryMove(PostrehAction.tap(Seat.a, wrong)), isFalse);
    expect(run.tryMove(PostrehAction.tap(Seat.a, right)), isTrue);
    expect(run.state.scoreA, 1);
    run.next();
    run.playDemo();
    expect(run.state.isFrozen(Seat.a), isTrue);
    expect(run.state.scoreA, 0);
  });

  testWidgets('the tutorial starts without the clock and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PostrehState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PostrehGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.postrehT1)), findsOneWidget);
    expect(state.order, 3);
    expect(state.scoreA, 1); // the demo took the middle card
    expect(state.tick, 0); // no clock during the lesson
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.postrehT1)), findsNothing);
    expect(state.order, defaultTuning.games.postreh.order);
    expect(state.scoreA + state.scoreB, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
