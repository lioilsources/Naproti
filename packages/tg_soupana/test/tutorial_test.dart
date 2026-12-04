import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_soupana/tg_soupana.dart';

SoupanaState initial() => SoupanaRules().init(soupanaConfigJson(defaultTuning.games.soupana), 1);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/soupana/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('soupana', tutorials['soupana']!, SoupanaTutorial(SoupanaRules(), s0.config), s0), isEmpty);
  });

  test('the demo slides into the target; any real throw of the child counts in step 2', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['soupana']!, SoupanaTutorial(SoupanaRules(), s0.config), s0);
    run.playDemo();
    expect(inHouse(s0.config, run.state.stones.single), isTrue);
    run.next();
    // Not in the rules' sample, but legal: a child's throw is continuous.
    expect(run.tryMove(const SoupanaAction(Seat.a, 37, 63)), isTrue);
  });

  test('step 4 wants a stone in the target: a throw that misses it is ignored', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['soupana']!, SoupanaTutorial(SoupanaRules(), s0.config), s0);
    while (run.index < 3) {
      run.next();
    }
    expect(run.tryMove(const SoupanaAction(Seat.a, 400, 100)), isFalse);
    expect(run.state.stones.length, 1);
    expect(run.tryMove(const SoupanaAction(Seat.a, 0, 57)), isTrue);
  });

  test('Fér hra: targetScale makes the target bigger only for that seat', () {
    final c = SoupanaRules().init({
      ...soupanaConfigJson(defaultTuning.games.soupana),
      'targetScale': {'a': 1500, 'b': 1000},
    }, 1).config;
    final d = c.houseR + c.stoneR + 1000;
    expect(inHouse(c, Stone(0, Seat.a, 0, d)), isTrue);
    expect(inHouse(c, Stone(1, Seat.b, 0, d)), isFalse);
    expect(endScore(c, [Stone(0, Seat.a, 0, d)])?.seat, Seat.a);
  });

  testWidgets('tutorial: the guide teaches first and can be skipped into the real game', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SoupanaState state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SoupanaGame(
            setup: TableSetup(
              tuning: defaultTuning,
              locale: 'cs',
              mode: SeatMode.solo,
              seed: 1,
              aiLevel: 2,
              noSwing: true,
              tutorial: true,
              game: GameId.soupana,
            ),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.soupanaT1)), findsOneWidget);
    expect(state.stones, hasLength(1)); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.soupanaT1)), findsNothing);
    expect(state.stones, isEmpty);
    expect(state.thrown, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
