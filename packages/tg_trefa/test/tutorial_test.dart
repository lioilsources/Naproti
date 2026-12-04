import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_trefa/tg_trefa.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/trefa/tutorial.yaml works on the real rules', () {
    final rules = TrefaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('trefa', tutorials['trefa']!, TrefaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 2 (target 25) refuses dice that cannot reach it', () {
    final rules = TrefaRules();
    final s0 = rules.init(const {}, 1);
    final run = TrefaTutorial(rules, s0.config);
    final tut = TutorialRun(tutorials['trefa']!, run, s0)..next();
    expect(tut.state.target, 25);
    expect(tut.tryMove(const TrefaAction(Seat.a, [20])), isFalse);
    expect(tut.tryMove(const TrefaAction(Seat.a, [6, 20])), isTrue);
  });

  test('fair play: extra throws never end farther from the target', () {
    final rules = TrefaRules();
    for (var seed = 1; seed <= 30; seed++) {
      for (final dice in const [
        [20],
        [4, 6],
        [8, 12, 20],
      ]) {
        final plain = rules.init(const {}, seed);
        final helped = rules.init(const {
          'extraRolls': [2, 0],
        }, seed);
        int dist(TrefaState s) => (s.sumOf(Seat.a) - plain.target).abs();
        final a = rules.apply(plain, TrefaAction(Seat.a, dice));
        final b = rules.apply(helped, TrefaAction(Seat.a, dice));
        expect(dist(b), lessThanOrEqualTo(dist(a)), reason: 'seed $seed dice $dice');
      }
    }
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late TrefaState state;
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
          child: TrefaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.trefaT1)), findsOneWidget);
    expect(state.dice[0], [4, 6]); // the guide's demo roll
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.trefaT1)), findsNothing);
    expect(state.score, [0, 0]);
    expect(state.round, 0);
  });
}
