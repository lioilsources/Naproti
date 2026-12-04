import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_knofliky/tg_knofliky.dart';

const screen = Size(400, 860);

void main() {
  KnoflikyState initial() => KnoflikyRules().init(knoflikyConfigJson(defaultTuning.games.knofliky), 1);

  // NAPROTI_PLAN 14: the tutorial runs without UI, every demo is legal and every expect can be met.
  test('content/games/knofliky/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('knofliky', tutorials['knofliky']!, KnoflikyTutorial(KnoflikyRules(), s0.config), s0), isEmpty);
  });

  test('any legal flick counts, and the goal step wants the ball hit', () {
    final rules = KnoflikyRules();
    final s0 = initial();
    final run = TutorialRun(tutorials['knofliky']!, KnoflikyTutorial(rules, s0.config), s0);
    run.next(); // step 2: any flick
    expect(run.tryMove(const KnoflikyAction(Seat.a, 2, 1234, 37)), isTrue); // not in the rules' sample
    run.next();
    run.playDemo(); // step 3: the guide scores
    expect(run.state.goal, 'a');
    run.next(); // step 4: the ball must move
    expect(run.tryMove(const KnoflikyAction(Seat.a, 1, 2700, 40)), isFalse); // away from the ball
    expect(run.tryMove(const KnoflikyAction(Seat.a, 0, 900, 50)), isTrue);
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KnoflikyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      noSwing: true,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KnoflikyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.knoflikyT1)), findsOneWidget);
    expect(state.ball, isNot(state.config.kickoff[ballIndex])); // the guide's demo flick moved the ball
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.knoflikyT1)), findsNothing);
    expect(state.flicks, 0);
    expect(state.ball, state.config.kickoff[ballIndex]); // a fresh game
  });
}
