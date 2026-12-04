import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_piskvorky/tg_piskvorky.dart';

const screen = Size(400, 860);

PiskvorkyTable rulesOfSize(int size) {
  final rules = PiskvorkyTable();
  final g = defaultTuning.games.piskvorky;
  rules.init({'size': size, 'aiErrorPct': g.aiErrorPct, 'defensePct': g.defensePct, 'fastMoves': g.fastMoves}, 1);
  return rules;
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move,
  // on the phone board and on the full one.
  for (final size in [defaultTuning.games.piskvorky.sizePhone, defaultTuning.games.piskvorky.size]) {
    test('content/games/piskvorky/tutorial.yaml works on the real rules ($size × $size)', () {
      final rules = rulesOfSize(size);
      final s0 = PiskvorkyTutorial(rules).setup(const {});
      expect(checkTutorial('piskvorky', tutorials['piskvorky']!, PiskvorkyTutorial(rules), s0), isEmpty);
    });
  }

  test('step 5 wants the block', () {
    final rules = rulesOfSize(9);
    final run = TutorialRun(tutorials['piskvorky']!, PiskvorkyTutorial(rules), PiskvorkyTutorial(rules).setup(const {}));
    while (run.index < 4) {
      run.next();
    }
    expect(run.tryMove(const PiskvorkyV2Action(Seat.a, 0)), isFalse);
    expect(run.tryMove(const PiskvorkyV2Action(Seat.a, 6 * 9 + 4)), isTrue);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PiskvorkySession session;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PiskvorkyGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.piskvorkyT1)), findsOneWidget);
    expect('a'.allMatches(session.state.board).length, 1); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.piskvorkyT1)), findsNothing);
    expect(session.state.board.contains('a'), isFalse); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
