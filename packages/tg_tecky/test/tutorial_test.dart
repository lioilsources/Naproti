import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_tecky/tg_tecky.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/tecky/tutorial.yaml works on the real rules', () {
    final rules = TeckyRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('tecky', tutorials['tecky']!, TeckyTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 3 closes the box and plays again, step 4 refuses a third side', () {
    final rules = TeckyRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['tecky']!, TeckyTutorial(rules, s0.config), s0);
    run.next();
    run.next();
    expect(run.state.size, 3);
    expect(run.tryMove(const TeckyAction(Seat.a, 13)), isTrue);
    expect(run.state.boxes[0], 'a');
    expect(run.state.turn, Seat.a);
    run.next();
    expect(run.tryMove(const TeckyAction(Seat.a, 3)), isFalse); // third side of box 0
    expect(run.tryMove(const TeckyAction(Seat.a, 13)), isFalse);
    expect(run.tryMove(const TeckyAction(Seat.a, 9)), isTrue);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late TeckyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.tecky,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TeckyGame(setup: setup, onExit: () {}, onState: (s) => state = s, size: 4),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.teckyT1)), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.size, 3);
    expect(state.lines[0], 'a'); // the guide's demo line
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.teckyT1)), findsNothing);
    expect(state.size, 4); // a fresh game
    expect(state.plies, 0);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
