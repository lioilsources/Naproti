import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_mankala/tg_mankala.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/mankala/tutorial.yaml works on the real rules', () {
    final rules = MankalaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('mankala', tutorials['mankala']!, MankalaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('step 2 wants the extra turn, step 3 the capture', () {
    final rules = MankalaRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['mankala']!, MankalaTutorial(rules, s0.config), s0);
    run.next();
    expect(run.tryMove(const MankalaAction(Seat.a, 1)), isFalse); // legal, but no extra turn
    expect(run.tryMove(const MankalaAction(Seat.a, 2)), isTrue);
    expect(run.state.turn, Seat.a);
    run.next();
    expect(run.tryMove(const MankalaAction(Seat.a, 1)), isTrue);
    expect(run.state.store(Seat.a), 5 + 1 + 5);
  });

  test('Fér hra (spec v2): fewerA / fewerB take stones from every pit of that seat, at least one stays', () {
    final s = MankalaRules().init(const {'stones': 4, 'fewerB': 2}, 1);
    expect(s.pits.sublist(0, 6), List.filled(6, 4));
    expect(s.pits.sublist(7, 13), List.filled(6, 2));
    final low = MankalaRules().init(const {'stones': 3, 'fewerA': 5}, 1);
    expect(low.pits.sublist(0, 6), List.filled(6, 1));
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late MankalaState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.mankala,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MankalaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.mankalaT1)), findsOneWidget);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.pits.sublist(0, 6), [0, 5, 5, 5, 5, 4]); // the guide's demo sowed pit 0
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.mankalaT1)), findsNothing);
    expect(state.plies, 0); // a fresh game
    expect(state.pits.sublist(0, 6), List.filled(6, defaultTuning.games.mankala.stones));
  });
}
