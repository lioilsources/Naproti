import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_petanque/tg_petanque.dart';

const screen = Size(400, 860);

void main() {
  final rules = PetanqueRules();
  PetanqueState initial() => rules.init(petanqueConfigJson(defaultTuning.games.petanque), 1);

  // NAPROTI_PLAN 14: the tutorial runs without UI, every demo is legal and every expect can be met.
  test('content/games/petanque/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('petanque', tutorials['petanque']!, PetanqueTutorial(rules, s0.config), s0), isEmpty);
  });

  test('any legal throw counts as legal, not just the sample; the last step wants the point', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['petanque']!, PetanqueTutorial(rules, s0.config), s0);
    run.next();
    expect(run.tryMove(const PetanqueAction(Seat.a, 37, 63)), isTrue);
    run
      ..next()
      ..next();
    expect(run.tryMove(const PetanqueAction(Seat.a, 0, 40)), isFalse); // falls short: B keeps the point
    expect(run.tryMove(const PetanqueAction(Seat.a, 0, 60)), isTrue);
  });

  test('Fér hra: a bigger jack zone wins a point the plain distance would lose', () {
    final c = initial().config;
    final helped = PetanqueConfig.fromJson({
      ...petanqueConfigJson(defaultTuning.games.petanque),
      'targetScale': {'a': 1500, 'b': 1000},
    });
    const jack = (x: 50000, y: 90000);
    const balls = [PBall(Seat.a, 50000, 80000), PBall(Seat.b, 50000, 98000)];
    expect(holder(c, balls, jack), Seat.b);
    expect(holder(helped, balls, jack), Seat.a);
  });

  testWidgets('tutorial: the guide starts the lesson and skipping starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PetanqueState state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PetanqueGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 1, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.petanqueT1)), findsOneWidget);
    expect(state.balls, hasLength(1)); // the demo threw
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.petanqueT1)), findsNothing);
    expect(state.balls, isEmpty);
    expect(state.throws, 0);
  });
}
