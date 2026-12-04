import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_vrhcaby/tg_vrhcaby.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  for (final junior in [false, true]) {
    test('content/games/vrhcaby/tutorial.yaml works on the real rules (junior: $junior)', () {
      final rules = VrhcabyRules();
      final s0 = rules.init({'junior': junior}, 1);
      expect(checkTutorial('vrhcaby', tutorials['vrhcaby']!, VrhcabyTutorial(rules, s0.config), s0), isEmpty);
    });
  }

  test('the dice are fixed by the setup; step 3 hits the blot, step 4 bears off', () {
    final rules = VrhcabyRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['vrhcaby']!, VrhcabyTutorial(rules, s0.config), s0);
    expect(run.state.dice, [3, 1]);
    run.next();
    run.next();
    expect(run.tryMove(const VrhcabyAction.move(Seat.a, 5, 3, 2)), isFalse); // legal, but no hit
    expect(run.tryMove(const VrhcabyAction.move(Seat.a, 10, 7, 3)), isTrue);
    expect(run.state.pos.barB, 1);
    run.next();
    expect(run.tryMove(const VrhcabyAction.move(Seat.a, 4, vrhcabyOff, 5)), isTrue);
    expect(run.state.pos.offA, 13);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late VrhcabyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.vrhcaby,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: VrhcabyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.vrhcabyT1)), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.pos.at(9, Seat.a), 1); // the guide's demo checker
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.vrhcabyT1)), findsNothing);
    expect(state.dice, isEmpty); // a fresh game: nobody rolled yet
    expect(state.turns, 0);
  });
}
