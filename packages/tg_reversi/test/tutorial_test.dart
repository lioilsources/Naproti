import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_reversi/tg_reversi.dart';

const screen = Size(400, 860);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/reversi/tutorial.yaml works on the real rules', () {
    final rules = ReversiTable();
    final s0 = rules.start(ReversiConfig.fromTuning(defaultTuning.games.reversi), 1);
    expect(checkTutorial('reversi', tutorials['reversi']!, ReversiTutorial(rules), s0), isEmpty);
  });

  test('step 4 turns two lines, step 5 takes the corner', () {
    final rules = ReversiTable();
    final s0 = rules.start(ReversiConfig.fromTuning(defaultTuning.games.reversi), 1);
    final run = TutorialRun(tutorials['reversi']!, ReversiTutorial(rules), s0);
    while (run.index < 3) {
      run.next();
    }
    expect(run.tryMove(const ReversiV2Action(Seat.a, 27)), isTrue);
    expect(run.state.board[19], 'a');
    expect(run.state.board[26], 'a');
    run.next();
    expect(run.tryMove(const ReversiV2Action(Seat.a, 1)), isFalse); // legal, but not the corner
    expect(run.tryMove(const ReversiV2Action(Seat.a, 0)), isTrue);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ReversiV2State state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ReversiGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.reversiT1)), findsOneWidget);
    expect(state.board[19], 'a'); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.reversiT1)), findsNothing);
    expect(state.board, reversiStartBoard.replaceAll('x', 'a').replaceAll('o', 'b')); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
