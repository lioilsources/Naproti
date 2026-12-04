import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_halma/tg_halma.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/halma/tutorial.yaml works on the real rules', () {
    final rules = HalmaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('halma', tutorials['halma']!, HalmaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the junior config still teaches on 8 × 8; the last step fills the corner and wins', () {
    final rules = HalmaRules();
    final s0 = rules.init(const {'size': 6, 'corner': 3}, 1);
    expect(checkTutorial('halma', tutorials['halma']!, HalmaTutorial(rules, s0.config), s0), isEmpty);
    final run = TutorialRun(tutorials['halma']!, HalmaTutorial(rules, s0.config), s0);
    while (run.index < run.script.steps.length - 1) {
      run.next();
    }
    expect(run.tryMove(const HalmaAction(Seat.a, 22, 31)), isFalse); // legal, but leaves a hole
    expect(run.tryMove(const HalmaAction(Seat.a, 38, 31)), isTrue);
    expect(run.state.winner, Seat.a);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late HalmaState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.halma,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: HalmaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.halmaT1)), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.board[49], 'a'); // the guide's demo step
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.halmaT1)), findsNothing);
    expect(state.plies, 0); // a fresh game
    expect(state.piecesOf(Seat.a).length, 10);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
