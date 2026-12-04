import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_dama/tg_dama.dart';

const screen = Size(400, 860);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/dama/tutorial.yaml works on the real rules', () {
    final rules = DamaTable();
    final s0 = rules.start(DamaConfig.fromTuning(defaultTuning.games.dama), 1);
    expect(checkTutorial('dama', tutorials['dama']!, DamaTutorial(rules), s0), isEmpty);
  });

  test('step 4 wants the double jump; the last step leaves a king', () {
    final rules = DamaTable();
    final s0 = rules.start(DamaConfig.fromTuning(defaultTuning.games.dama), 1);
    final run = TutorialRun(tutorials['dama']!, DamaTutorial(rules), s0);
    while (run.index < 3) {
      run.next();
    }
    expect(run.tryMove(const DamaV2Action(Seat.a, [29, 22])), isFalse); // not a legal move: the jump goes on
    expect(run.tryMove(const DamaV2Action(Seat.a, [29, 22, 15])), isTrue);
    expect(run.state.board[15], 'a');
    run.next();
    expect(run.tryMove(const DamaV2Action(Seat.a, [5, 0])), isTrue);
    expect(run.state.board[0], 'A');
  });

  test('Fér hra: fewer men from the back row, the score counts only men taken', () {
    final rules = DamaTable();
    final g = defaultTuning.games.dama;
    final s = rules.init({
      'aiDepth': g.aiDepth,
      'aiErrorPct': g.aiErrorPct,
      'quietLimit': g.quietLimit,
      'fastPlies': g.fastPlies,
      'fewer': {'a': 0, 'b': 2},
    }, 1);
    expect(s.board.substring(0, 4), '..bb');
    expect(s.board.substring(28), 'aaaa');
    expect(s.toJson()['fewer'], {'a': 0, 'b': 2});
    final end = rules.apply(s, const DamaV2Action.timeout());
    expect(rules.result(end)!.scoreA, 0);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late DamaSession session;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DamaGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.damaT1)), findsOneWidget);
    expect(session.state.board[18], 'a'); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.damaT1)), findsNothing);
    expect(session.state.board, startBoard.replaceAll('w', 'a')); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
