import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_ctyri/tg_ctyri.dart';

const screen = Size(400, 860);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/ctyri/tutorial.yaml works on the real rules', () {
    final rules = CtyriTable();
    final s0 = rules.start(CtyriConfig.fromTuning(defaultTuning.games.ctyri), 1);
    expect(checkTutorial('ctyri', tutorials['ctyri']!, CtyriTutorial(rules), s0), isEmpty);
  });

  test('step 4 wants the winning drop, step 5 the block', () {
    final rules = CtyriTable();
    final s0 = rules.start(CtyriConfig.fromTuning(defaultTuning.games.ctyri), 1);
    final run = TutorialRun(tutorials['ctyri']!, CtyriTutorial(rules), s0);
    while (run.index < 3) {
      run.next();
    }
    expect(run.tryMove(const CtyriV2Action(Seat.a, 0)), isFalse);
    expect(run.tryMove(const CtyriV2Action(Seat.a, 5)), isTrue);
    expect(run.state.winner, Seat.a);
    run.next();
    expect(run.tryMove(const CtyriV2Action(Seat.a, 3)), isFalse);
    expect(run.tryMove(const CtyriV2Action(Seat.a, 4)), isTrue);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late CtyriSession session;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CtyriGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.ctyriT1)), findsOneWidget);
    expect(session.state.discs, 1); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.ctyriT1)), findsNothing);
    expect(session.state.discs, 0); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
