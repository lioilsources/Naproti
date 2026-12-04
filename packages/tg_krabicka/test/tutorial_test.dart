import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_krabicka/tg_krabicka.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/krabicka/tutorial.yaml works on the real rules', () {
    final rules = KrabickaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('krabicka', tutorials['krabicka']!, KrabickaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 3 wants the whole box shut', () {
    final rules = KrabickaRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['krabicka']!, KrabickaTutorial(rules, s0.config), s0)
      ..next()
      ..next();
    expect(run.tryMove(const KrabickaAction.shut(Seat.a, [1, 2, 3])), isTrue);
    expect(run.state.shut, [1, 0]);
  });

  test('fair play: with a spare roll a blocked roll keeps the turn', () {
    final rules = KrabickaRules();
    const roll = KrabickaAction.roll(Seat.a, 2);
    final setup = {
      'open': [9],
      'rng': 2,
    };
    final plain = KrabickaTutorial(rules, KrabickaConfig()).setup(setup);
    expect(rules.apply(plain, roll).turn, Seat.b); // 1 + 1 fits nothing: the turn ends
    final s = KrabickaTutorial(rules, KrabickaConfig(extraRolls: const [1, 0])).setup(setup);
    expect(s.spare, [1, 0]);
    final next = rules.apply(s, roll);
    expect(next.turn, Seat.a);
    expect(next.need, 0);
    expect(next.spare, [0, 0]);
    final blocked = rules.events(s, roll, next).firstWhere((e) => e.type == GameEventType.blocked);
    expect(blocked.detail, 'again');
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KrabickaState state;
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
          child: KrabickaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.krabickaT1)), findsOneWidget);
    expect(state.need, 6); // the guide's demo roll: 4 + 2
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.krabickaT1)), findsNothing);
    expect(state.score, [0, 0]);
  });
}
