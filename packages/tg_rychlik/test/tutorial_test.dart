import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_rychlik/tg_rychlik.dart';

const screen = Size(400, 860);

void main() {
  final g = defaultTuning.games.rychlik;
  RychlikState initial(RychlikRules rules) =>
      rules.init({'ranks': g.ranks, 'colors': g.colors, 'hand': g.hand, 'row': g.row, 'wrap': g.wrap}, 1);

  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/rychlik/tutorial.yaml works on the real rules', () {
    final rules = RychlikRules();
    final s0 = initial(rules);
    expect(checkTutorial('rychlik', tutorials['rychlik']!, RychlikTutorial(rules, s0.config), s0), isEmpty);
  });

  test('ten goes on one, the stalled table flips, then the player can play again', () {
    final rules = RychlikRules();
    final s0 = initial(rules);
    final run = TutorialRun(tutorials['rychlik']!, RychlikTutorial(rules, s0.config), s0);
    run.next();
    run.next(); // step 3: ten on one
    expect(run.tryMove(const RychlikAction.play(Seat.a, 1, 0)), isFalse); // a four does not fit
    expect(run.tryMove(const RychlikAction.play(Seat.a, 0, 0)), isTrue);
    run.next(); // step 4: nobody can play
    expect(rules.stalled(run.state), isTrue);
    run.playDemo();
    expect([run.state.config.rankOf(run.state.top(0)), run.state.config.rankOf(run.state.top(1))], [6, 7]);
    run.next();
    expect(run.tryMove(const RychlikAction.play(Seat.a, 0, 0)), isTrue);
  });

  testWidgets('tutorial: the guide talks, the player plays, skip starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late RychlikState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RychlikGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.rychlikT1)), findsOneWidget);
    expect(state.config.rankOf(state.top(0)), 4); // the demo put the four on the five
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.rychlikT2)), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.rychlikT2)), findsNothing);
    expect(state.plays, [0, 0]);
    expect(state.stocks[0].length, g.hand - g.row); // a fresh deal
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
