import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_prsi/tg_prsi.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/prsi/tutorial.yaml works on the real rules', () {
    final table = PrsiTable();
    final s0 = table.start(PrsiConfig.fromTuning(defaultTuning.games.prsi), 1);
    expect(checkTutorial('prsi', tutorials['prsi']!, PrsiTutorial(table), s0), isEmpty);
  });

  test('after the seven only drawing is possible, and it draws two', () {
    final table = PrsiTable();
    final s0 = table.start(PrsiConfig.fromTuning(defaultTuning.games.prsi), 1);
    final run = TutorialRun(tutorials['prsi']!, PrsiTutorial(table), s0);
    while (run.index < 3) {
      run.next();
    }
    run.playDemo();
    expect(table.legalActions(run.state, Seat.a), [const PrsiV2Action.draw(Seat.a)]);
    run.next();
    expect(run.tryMove(const PrsiV2Action.draw(Seat.a)), isTrue);
    expect(run.state.hand(Seat.a).length, 5);
    run.next();
    expect(run.tryMove(const PrsiV2Action.play(Seat.a, 17)), isFalse); // illegal: not the svršek
    expect(run.tryMove(const PrsiV2Action.play(Seat.a, 13, 2)), isTrue);
    expect(run.state.suit, 2);
  });

  testWidgets('the tutorial starts and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PrsiV2State state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PrsiGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.prsiT1)), findsOneWidget);
    expect(state.hand(Seat.a), [2, 17, 27, 12]);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.prsiT1)), findsNothing);
    expect(state.round, 1);
    expect(state.hand(Seat.a).length, defaultTuning.games.prsi.hand);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
