import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sachy/tg_sachy.dart';

const screen = Size(400, 860);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/sachy/tutorial.yaml works on the real rules', () {
    final rules = SachyRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('sachy', tutorials['sachy']!, SachyTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the last step: only the rook to a8 counts, and it mates', () {
    final rules = SachyRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['sachy']!, SachyTutorial(rules, s0.config), s0);
    while (run.index < 4) {
      run.next();
    }
    expect(run.tryMove(SachyAction(Seat.a, SachyTutorial.square('a1'), SachyTutorial.square('a7'))), isFalse);
    expect(run.tryMove(SachyAction(Seat.a, SachyTutorial.square('a1'), SachyTutorial.square('a8'))), isTrue);
    expect(run.state.end, SachyEnd.mate);
    expect(run.state.winner, Seat.a);
  });

  test('Fér hra: the stronger seat starts without its b-knight, then its a-rook', () {
    expect(oddsStart(junior: false, fewerB: 1).substring(0, 8), 'r.bqkbnr');
    expect(oddsStart(junior: false, fewerA: 2).substring(56), '..BQKBNR');
    expect(oddsStart(junior: true, fewerB: 2).substring(0, 5), '..bqk');
    final rules = SachyRules();
    final s = rules.init({'start': oddsStart(junior: false, fewerA: 2)}, 1);
    expect(s.turn, Seat.a);
    expect(rules.stateToJson(s)['castle'], 'Kkq'); // no rook on a1: no long castling for A
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SachyState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, seed: 3, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SachyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.sachyT1)), findsOneWidget);
    expect(state.board[SachyTutorial.square('a5')], 'R'); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.sachyT1)), findsNothing);
    expect(state.board, fullStart); // a fresh game
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
