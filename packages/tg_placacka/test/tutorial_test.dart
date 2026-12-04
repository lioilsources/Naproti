import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_placacka/tg_placacka.dart';

import 'game_test.dart' show screen, slapOf, stackOf;

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/placacka/tutorial.yaml works on the real rules', () {
    final rules = PlacackaRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('placacka', tutorials['placacka']!, PlacackaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('a slap counts only on the pair the guide flipped; a false slap costs the guide a card', () {
    final rules = PlacackaRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['placacka']!, PlacackaTutorial(rules, s0.config), s0);
    run.next();
    run.next(); // step 3
    expect(run.tryMove(const PlacackaAction.slap(Seat.a)), isFalse); // no pair yet
    run.playDemo();
    expect(run.state.match, isTrue);
    expect(run.tryMove(const PlacackaAction.slap(Seat.a)), isTrue);
    expect(run.state.stackA.length, 3 + 3);
    run.next(); // step 4
    run.playDemo();
    expect(run.state.stackA, [1, 3, 0]);
    expect(run.state.falsesB, 1);
  });

  testWidgets('tutorial: flip, then skip starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PlacackaState state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PlacackaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.placackaT1)), findsOneWidget);
    await tester.tapAt(slapOf(Seat.a)); // not what the step asks: nothing happens
    await tester.pump();
    expect(state.pile, isEmpty);
    await tester.tapAt(stackOf(Seat.a));
    await tester.pump();
    expect(state.pile, [2]);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.placackaT2)), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.placackaT2)), findsNothing);
    expect(state.pile, isEmpty);
    expect(state.stackA.length + state.stackB.length, state.config.cards); // a fresh deal
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
