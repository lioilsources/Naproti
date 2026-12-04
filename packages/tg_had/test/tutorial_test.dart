import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_had/tg_had.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.had;
final rules = HadTable();
HadV2State initial() => rules.start(HadV2Config.fromTuning(g), 1);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/had/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('had', tutorials['had']!, HadTutorial(rules, s0.config), s0), isEmpty);
  });

  test('a turn plays until snake A steps; the wall step takes only up or down', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['had']!, HadTutorial(rules, s0.config), s0);
    run.playDemo();
    expect(run.state.a.head, (8, 5));
    run
      ..next()
      ..next()
      ..next();
    expect(run.tryMove(const HadV2Action.turn(Seat.a, 1)), isFalse); // straight into the wall
    expect(run.tryMove(const HadV2Action.turn(Seat.a, 2)), isTrue);
    expect(run.state.a.head, (14, 7));
    expect(run.state.a.crash, isFalse);
  });

  test('fair play: a snake at speedPct 50 steps half as often (spec v3)', () {
    var s = rules.start(HadV2Config.fromTuning(g, speedPct: const [100, 50]), 1);
    final step = s.a.interval;
    expect(s.config.stepTicks(Seat.b, step), 2 * step);
    final a0 = s.a.head, b0 = s.b!.head;
    s = rules.apply(s, HadV2Action.tick(2 * step));
    expect(s.a.head, (a0.$1, a0.$2 + 2));
    expect(s.b!.head, (b0.$1, b0.$2 - 1));
  });

  testWidgets('the tutorial starts with the clock standing, then can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late HadV2State state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      aiLevel: 2,
      tutorial: true,
      game: GameId.had,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: HadGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.hadT1)), findsOneWidget);
    expect(state.a.head, (8, 5)); // the guide's demo turn, one step, then the clock stands
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.hadT1)), findsNothing);
    expect(state.a.body.length, 3);
    expect(state.a.head, isNot((8, 5)));
  });
}
