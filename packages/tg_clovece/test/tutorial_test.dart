import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_clovece/tg_clovece.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  for (final figures in [4, 2]) {
    test('content/games/clovece/tutorial.yaml works on the real rules ($figures figures)', () {
      final rules = CloveceRules();
      final s0 = rules.init({'figures': figures}, 1);
      expect(checkTutorial('clovece', tutorials['clovece']!, CloveceTutorial(rules, s0.config), s0), isEmpty);
    });
  }

  test('the roll is fixed by the setup; step 3 sends the other figure home, step 4 reaches the goal', () {
    final rules = CloveceRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['clovece']!, CloveceTutorial(rules, s0.config), s0);
    expect(run.state.moving, isTrue);
    expect(run.state.roll, 6);
    run.playDemo();
    expect(run.state.a[0], 0);
    run.next();
    run.next();
    expect(run.tryMove(const CloveceAction.move(Seat.a, 1)), isFalse); // legal, but no capture
    expect(run.tryMove(const CloveceAction.move(Seat.a, 0)), isTrue);
    expect(run.state.b[0], -1);
    run.next();
    expect(run.tryMove(const CloveceAction.move(Seat.a, 0)), isTrue);
    expect(run.state.home(Seat.a), 2);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late CloveceState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.clovece,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CloveceGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.cloveceT1)), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.a[0], 0); // the guide's demo: out of home onto the start
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.cloveceT1)), findsNothing);
    expect(state.plies, 0); // a fresh game
    expect(state.a, everyElement(-1));
  });
}
