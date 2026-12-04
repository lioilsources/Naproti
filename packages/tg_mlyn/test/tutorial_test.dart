import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_mlyn/tg_mlyn.dart';

const screen = Size(400, 860);

Map<String, Object?> vectorConfig() {
  final g = defaultTuning.games.mlyn;
  return {
    'aiDepth': g.aiDepth,
    'aiErrorPct': g.aiErrorPct,
    'quietLimit': g.quietLimit,
    'flying': g.flying,
    'star3Pieces': g.star3Pieces,
  };
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/mlyn/tutorial.yaml works on the real rules', () {
    final rules = MlynTable();
    final s0 = rules.init(vectorConfig(), 1);
    expect(checkTutorial('mlyn', tutorials['mlyn']!, MlynTutorial(rules), s0), isEmpty);
  });

  test('the last step: three stones jump into a mill', () {
    final rules = MlynTable();
    final s0 = rules.init(vectorConfig(), 1);
    final run = TutorialRun(tutorials['mlyn']!, MlynTutorial(rules), s0);
    while (run.index < 5) {
      run.next();
    }
    expect(run.tryMove(const MlynV2Action(Seat.a, 22, 23, -1)), isFalse); // a slide, not the jump
    expect(run.tryMove(const MlynV2Action(Seat.a, 9, 23, 0)), isTrue);
    expect(run.state.board[23], 'a');
    expect(run.state.board[0], '.');
  });

  test('Fér hra: fewer stones in hand, the score counts only stones taken', () {
    final rules = MlynTable();
    final s = rules.init({
      ...vectorConfig(),
      'fewer': {'a': 2, 'b': 0},
    }, 1);
    expect(s.hand(Seat.a), 7);
    expect(s.hand(Seat.b), 9);
    expect(s.toJson()['fewer'], {'a': 2, 'b': 0});
    final end = rules.apply(s, const MlynV2Action.timeout());
    expect(rules.result(end)!.winner, Seat.b);
    expect(rules.result(end)!.scoreB, 0);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late MlynSession session;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MlynGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.mlynT1)), findsOneWidget);
    expect(session.state.board[19], 'a'); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.mlynT1)), findsNothing);
    expect(session.state.hand(Seat.a) + session.state.hand(Seat.b) + session.state.plies, 18); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
