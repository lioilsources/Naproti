import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

DesetitisicTable started({List<int> extraRolls = const [0, 0]}) {
  final t = DesetitisicTable();
  t.start(desetitisicConfig(defaultTuning.games.desetitisic), 1, extraRolls: extraRolls);
  return t;
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/desetitisic/tutorial.yaml works on the real rules', () {
    final t = DesetitisicTable();
    final s0 = t.start(desetitisicConfig(defaultTuning.games.desetitisic), 1);
    expect(checkTutorial('desetitisic', tutorials['desetitisic']!, DesetitisicTutorial(t), s0), isEmpty);
  });

  test('step 2 wants exactly the one and the five', () {
    final t = DesetitisicTable();
    final s0 = t.start(desetitisicConfig(defaultTuning.games.desetitisic), 1);
    final run = TutorialRun(tutorials['desetitisic']!, DesetitisicTutorial(t), s0)..playDemo();
    run.next();
    expect(run.state.roll, [4, 6, 6, 5, 2, 1]);
    expect(run.tryMove(const DesetitisicV2Action.keep(Seat.a, [5])), isFalse); // the one alone
    expect(run.tryMove(const DesetitisicV2Action.keep(Seat.a, [3, 5])), isTrue);
    expect(run.state.turnScore, 150);
  });

  test('fair play: a spare roll throws a bust away and keeps the turn score', () {
    final t = started(extraRolls: [1, 0]);
    final setup = DesetitisicTutorial(t).setup({'phase': 'decide', 'dice': 2, 'turnScore': 350, 'rng': 1});
    final s = DesetitisicV2State(setup.inner, spare: const [1, 0]);
    final next = t.apply(s, const DesetitisicV2Action.roll(Seat.a));
    expect(next.turn, Seat.a);
    expect(next.turnScore, 350);
    expect(next.spareOf(Seat.a), 0);
    final events = t.events(s, const DesetitisicV2Action.roll(Seat.a), next);
    expect(events.last.type, GameEventType.blocked);
    expect(events.last.detail, 'again');
    // Without a spare roll the same bust ends the turn.
    final lost = t.apply(DesetitisicV2State(setup.inner), const DesetitisicV2Action.roll(Seat.a));
    expect(lost.turn, Seat.b);
    expect(lost.score(Seat.a), 0);
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late DesetitisicV2State state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DesetitisicGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.desetitisicT1)), findsOneWidget);
    expect(state.roll, [4, 6, 6, 5, 2, 1]); // the demo roll played
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.desetitisicT1)), findsNothing);
    expect(state.score(Seat.a) + state.score(Seat.b), 0); // a fresh game
  });
}
