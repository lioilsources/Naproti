import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pinkani/tg_pinkani.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/pinkani/tutorial.yaml works on the real rules', () {
    final rules = PinkaniRules();
    final s0 = rules.start(const PinkaniConfig(), 1);
    expect(checkTutorial('pinkani', tutorials['pinkani']!, PinkaniTutorial(rules, s0.config), s0), isEmpty);
  });

  test('every step bounces the ball back; a wrong spot is ignored', () {
    final rules = PinkaniRules();
    final s0 = rules.start(const PinkaniConfig(), 1);
    final ad = PinkaniTutorial(rules, s0.config);
    final run = TutorialRun(tutorials['pinkani']!, ad, s0)..playDemo();
    expect(run.state.hits, 1);
    run.next();
    final wrong = ad.demo(const {'by': 'a', 'at': 'right'}, run.state);
    expect(run.tryMove(wrong), isFalse);
    expect(run.tryMove(ad.demo(const {'by': 'a', 'at': 'ball'}, run.state)), isTrue);
    expect(run.state.hits, 1);
    expect(run.state.ball.vy, greaterThan(0));
  });

  test('fair play: a narrower paddle misses what the full one reaches', () {
    final rules = PinkaniRules();
    for (final (half, hit) in [(null, true), (450, false)]) {
      final c = PinkaniConfig(halfB: half);
      expect(c.halfOf(Seat.a), c.paddleHalf);
      final s0 = rules.start(c, 1);
      final line = c.lineOf(Seat.b);
      final s = PinkaniState(
        config: c,
        tick: 0,
        ball: PinkaniBall(3700, line - 30, 0, 70), // 700 off the paddle centre
        a: const PinkaniPaddle(3000, 3000),
        b: const PinkaniPaddle(3000, 3000),
        scoreA: 0,
        scoreB: 0,
        speed: 70,
        hits: 0,
        serves: 0,
        pause: 0,
        over: false,
        rng: s0.rng,
      );
      expect(rules.apply(s, const PinkaniAction.tick(1)).hits, hit ? 1 : 0, reason: 'halfB $half');
    }
    // The paddle centre is clipped by its own half width.
    final c = const PinkaniConfig(halfB: 450);
    expect(c.clipPaddle(0, Seat.b), 450);
    expect(c.clipPaddle(0, Seat.a), c.paddleHalf);
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PinkaniState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PinkaniGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.pinkaniT1)), findsOneWidget);
    expect(state.hits, 1); // the guide's demo bounce
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.pinkaniT1)), findsNothing);
    expect(state.scoreA + state.scoreB, 0);
  });
}
