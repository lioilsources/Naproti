import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_plechovky/tg_plechovky.dart';

const screen = Size(400, 860);

PlechovkyTutorial adapter(PlechovkyRules rules, PlechovkyState s0) => PlechovkyTutorial(rules, s0.config);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal throw.
  test('content/games/plechovky/tutorial.yaml works on the real rules', () {
    final rules = PlechovkyRules();
    final s0 = rules.start(PlechovkyConfig.fromTuning(defaultTuning.games.plechovky));
    expect(checkTutorial('plechovky', tutorials['plechovky']!, adapter(rules, s0), s0), isEmpty);
  });

  test('the demos knock cans down; the base demo clears the shelf; any throw counts in step 2', () {
    final rules = PlechovkyRules();
    final s0 = rules.start(PlechovkyConfig.fromTuning(defaultTuning.games.plechovky));
    final run = TutorialRun(tutorials['plechovky']!, adapter(rules, s0), s0);
    run.playDemo();
    expect(run.state.standing, lessThan(6));
    run.next();
    // A child's throw is continuous: not one of the rules' sample, still legal.
    expect(run.tryMove(const PlechovkyAction(Seat.a, 31234, 3, 47)), isTrue);
    run.next();
    run.playDemo();
    expect(run.state.last.cleared, isTrue);
    run.next();
    // A throw past the pyramid knocks nothing down: ignored.
    expect(run.tryMove(const PlechovkyAction(Seat.a, 48000, 25, 85)), isFalse);
    expect(run.tryMove(const PlechovkyAction(Seat.a, 30000, 0, 85)), isTrue);
  });

  test('Fér hra: targetScale gives the helped seat a bigger ball', () {
    final c = PlechovkyConfig.fromJson({
      ...plechovkyConfigJson(defaultTuning.games.plechovky),
      'targetScale': {'a': 1500, 'b': 1000},
    });
    expect(c.ballROf(Seat.a), c.ballR * 3 ~/ 2);
    expect(c.ballROf(Seat.b), c.ballR);
  });

  testWidgets('tutorial: the guide teaches first, skip starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PlechovkyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 3,
      noSwing: true,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PlechovkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.plechovkyT1)), findsOneWidget);
    expect(state.standing, lessThan(6)); // the demo threw during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.plechovkyT1)), findsNothing);
    expect(state.standing, 6); // a fresh game
    expect(state.balls, 0);
  });
}
