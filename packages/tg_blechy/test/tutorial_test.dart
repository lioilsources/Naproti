import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_blechy/tg_blechy.dart';

import 'game_test.dart' show flick, g, restSteps, screen, seedWhereAStarts, settle;

BlechyConfig get config => blechyConfig(g, scatterA: g.seatScatter, scatterB: g.seatScatter);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal flick.
  test('content/games/blechy/tutorial.yaml works on the real rules', () {
    final rules = BlechyRules();
    final s0 = rules.start(config, 1);
    expect(checkTutorial('blechy', tutorials['blechy']!, BlechyTutorial(rules, config), s0), isEmpty);
  });

  test('the demos land as the guide says: in the bowl, closer, and a nudged flea falls in for B', () {
    final rules = BlechyRules();
    final run = TutorialRun(tutorials['blechy']!, BlechyTutorial(rules, config), rules.start(config, 1));
    run.playDemo();
    expect(run.state.a[0].at, CounterAt.bowl);
    run
      ..next()
      ..next();
    run.playDemo();
    expect(run.state.a[0].at, CounterAt.field);
    expect(config.bowlD2(run.state.a[0].x, run.state.a[0].y), lessThan(150 * 150));
    run
      ..next()
      ..next();
    run.playDemo();
    expect(run.state.b[0].at, CounterAt.bowl);
  });

  test('any legal flick by A counts in step 2, a flick that misses the bowl does not in step 4', () {
    final rules = BlechyRules();
    final run = TutorialRun(tutorials['blechy']!, BlechyTutorial(rules, config), rules.start(config, 1));
    run.next();
    expect(run.tryMove(const BlechyAction(Seat.a, 0, 37, 111)), isTrue);
    run
      ..next()
      ..next();
    expect(run.tryMove(const BlechyAction(Seat.a, 0, 40, 120)), isFalse);
    expect(run.tryMove(const BlechyAction(Seat.a, 0, 150, 250)), isTrue);
  });

  testWidgets('tutorial: the guide starts it, the player flicks, skip starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BlechyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: seedWhereAStarts(),
      aiLevel: 3,
      noSwing: true,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: BlechyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await settle(tester, 30);
    expect(find.text(tr('cs', MessageKey.blechyT1)), findsOneWidget);
    expect(state.a[0].at, CounterAt.bowl); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.blechyT2)), findsOneWidget);
    await flick(tester, Seat.a);
    await settle(tester, restSteps + 10);
    expect(find.text(tr('cs', MessageKey.blechyT3)), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await settle(tester, 30);
    expect(find.text(tr('cs', MessageKey.blechyT3)), findsNothing);
    expect([state.usedA, state.usedB, state.potted(Seat.a)], [0, 0, 0]); // a fresh game
  });
}
