import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_rybky/tg_rybky.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.rybky;
final rules = RybkyRules();
RybkyState initial() => rules.init(rybkyConfig(g), 1);

/// Screen point of pond point ([x], [y]) with seat A at the bottom (no flip).
Offset pondOnScreen(int x, int y) {
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.width / g.height,
  ).table;
  return table.topLeft + PondView(table.size, width: g.width, height: g.height, flip: false).toScreen(x, y);
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/rybky/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('rybky', tutorials['rybky']!, RybkyTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the big-fish step refuses the small fish', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['rybky']!, RybkyTutorial(rules, s0.config), s0)
      ..next()
      ..next();
    expect(run.tryMove(const RybkyAction.cast(Seat.a, 250, 950)), isFalse);
    expect(run.tryMove(const RybkyAction.cast(Seat.a, 700, 1100)), isTrue);
    expect(run.state.scoreA, g.points[2]);
  });

  test('fair play: the held-back line is back later at the start and after a cast (spec v2)', () {
    var s = rules.init({
      ...rybkyConfig(g),
      'delay': [0, 9],
    }, 1);
    expect(s.readyA, 0);
    expect(s.readyB, 9);
    expect(rules.canCast(s, Seat.b), isFalse);
    s = rules.apply(s, const RybkyAction.tick(9));
    s = rules.apply(s, const RybkyAction.cast(Seat.b, 500, 100));
    expect(s.readyB, 9 + 9 + (s.caughtB > 0 ? g.reelTicks : g.missTicks));
  });

  testWidgets('the tutorial starts on a still pond, a tap catches, and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late RybkyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      aiLevel: 2,
      tutorial: true,
      game: GameId.rybky,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RybkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.rybkyT1)), findsOneWidget);
    expect(state.tick, 0);
    expect(state.caughtA, 1); // the guide's demo cast
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.rybkyT2)), findsOneWidget);
    await tester.tapAt(pondOnScreen(320 + 30, 1050)); // near the fish, within its reach
    await tester.pump();
    expect(state.caughtA, 1);
    expect(state.fish, isEmpty);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.rybkyT2)), findsNothing);
    expect(state.caughtA, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5)); // let delayed tutorial steps run out
  });
}
