import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sneci/tg_sneci.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/sneci/tutorial.yaml works on the real rules', () {
    final rules = SneciRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('sneci', tutorials['sneci']!, SneciTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the last step: seat A\'s snail crawls into the finish and wins', () {
    final rules = SneciRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['sneci']!, SneciTutorial(rules, s0.config), s0)
      ..next()
      ..next()
      ..playDemo();
    expect(run.state.winner, Seat.a);
  });

  test('fair play: a face of somebody else\'s snail is rolled again', () {
    final rules = SneciRules();
    final setup = {
      'pos': [2, 1, 3, 1, 2, 0],
      'owner': 'a.bb.a',
      'turn': 'a',
      'rng': 3,
    };
    const roll = SneciAction.roll(Seat.a);
    final plain = SneciTutorial(rules, SneciConfig()).setup(setup);
    final p = rules.apply(plain, roll);
    expect(p.last, 4); // snail 3 belongs to B
    final helped = SneciTutorial(rules, SneciConfig(extraRolls: const [1, 0])).setup(setup);
    final h = rules.apply(helped, roll);
    expect(h.last, 6); // snail 5 belongs to A
    expect(rules.events(helped, roll, h).first.detail, 'again');
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SneciState state;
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
          child: SneciGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.sneciT1)), findsOneWidget);
    expect(state.pos, [0, 1, 0, 1, 0, 0]);
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.sneciT1)), findsNothing);
    expect(state.owner.where((o) => o != null).length, lessThanOrEqualTo(1)); // a fresh draft
  });
}
