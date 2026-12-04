import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sirky/tg_sirky.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/sirky/tutorial.yaml works on the real rules', () {
    final table = SirkyTable();
    final s0 = table.start(SirkyConfig.fromTuning(defaultTuning.games.sirky), 1);
    expect(checkTutorial('sirky', tutorials['sirky']!, SirkyTutorial(table), s0), isEmpty);
  });

  test('step 3 leaves the last match to the other seat, step 4 leaves five', () {
    final table = SirkyTable();
    final s0 = table.start(SirkyConfig.fromTuning(defaultTuning.games.sirky), 1);
    final run = TutorialRun(tutorials['sirky']!, SirkyTutorial(table), s0);
    run.next();
    run.next();
    expect(run.state.left, 3);
    expect(run.tryMove(const SirkyV2Action(Seat.a, 3)), isFalse); // takes the last match itself
    expect(run.tryMove(const SirkyV2Action(Seat.a, 2)), isTrue);
    expect(run.state.left, 1);
    expect(run.state.turn, Seat.b);
    run.next();
    expect(run.tryMove(const SirkyV2Action(Seat.a, 1)), isTrue);
    expect(run.state.left, 5);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SirkyV2State state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.sirky,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SirkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.sirkyT1)), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.left, 8); // the guide's demo took two
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.sirkyT1)), findsNothing);
    expect(state.left, defaultTuning.games.sirky.start); // a fresh game
  });
}
