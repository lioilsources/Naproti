import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_petr/tg_petr.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/petr/tutorial.yaml works on the real rules', () {
    final rules = PetrRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('petr', tutorials['petr']!, PetrTutorial(rules, s0.config), s0), isEmpty);
  });

  test('after the guide took Peter, step 4 refuses Peter and step 5 wants a shuffle', () {
    final rules = PetrRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['petr']!, PetrTutorial(rules, s0.config), s0);
    run
      ..next()
      ..next();
    run.playDemo();
    expect(run.state.hand(Seat.b), [2, 5, 8]);
    expect(run.state.knows, Seat.a);
    run.next();
    expect(run.tryMove(const PetrAction.draw(Seat.a, 2)), isFalse); // Peter
    expect(run.tryMove(const PetrAction.draw(Seat.a, 0)), isTrue);
    expect(run.state.discards(Seat.a), [2]);
    run.next();
    expect(run.tryMove(const PetrAction.shuffle(Seat.a)), isTrue);
    expect(run.state.knows, isNull);
  });

  testWidgets('the tutorial starts and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PetrState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PetrGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.petrT1)), findsOneWidget);
    expect(state.handA, [1, 4, 6]);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.petrT1)), findsNothing);
    expect(state.draws, 0);
    expect(
      state.handA.length + state.handB.length + 2 * (state.discardsA.length + state.discardsB.length),
      2 * defaultTuning.games.petr.pairs + 1,
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
