import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_prase/tg_prase.dart';

import 'game_test.dart' show screen, settle;
import 'table_rules_test.dart' show cfg;

void main() {
  PraseV2State initial(PraseTable t) {
    final g = defaultTuning.games.prase;
    return t.start(PraseConfig.fromTuning(g), 1, nearWin: g.nearWin);
  }

  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/prase/tutorial.yaml works on the real rules (through the adapter)', () {
    final t = PraseTable();
    final s0 = initial(t);
    expect(checkTutorial('prase', tutorials['prase']!, PraseTutorial(t), s0), isEmpty);
  });

  test('the lesson shows what it says: a four, a lost gain on the one, the winning bank', () {
    final t = PraseTable();
    final run = TutorialRun(tutorials['prase']!, PraseTutorial(t), initial(t));
    expect(run.tryMove(const PraseV2Action.roll(Seat.a)), isTrue);
    expect(run.state.turnScore, 4);
    run.next();
    run.next();
    run.playDemo();
    expect([run.state.die, run.state.turn, run.state.score(Seat.b)], [1, Seat.a, 20]);
    run.next();
    expect(run.tryMove(const PraseV2Action.hold(Seat.a)), isTrue);
    expect(t.result(run.state)!.winner, Seat.a);
  });

  test('Fér hra: one one per turn is taken back for the helped seat only', () {
    final t = PraseTable();
    // Seed 6: A rolls 1, 3, 3, 1 (spec vector fair-play-a-one-extra-roll).
    var s = t.init({...cfg, 'extraRollsA': 1}, 6);
    var prev = s;
    s = t.apply(s, const PraseV2Action.roll(Seat.a));
    expect([s.die, s.bust, s.turn, s.saved], [1, false, Seat.a, 1]);
    expect(t.events(prev, const PraseV2Action.roll(Seat.a), s).single.detail, 'saved');
    s = t.apply(s, const PraseV2Action.roll(Seat.a));
    s = t.apply(s, const PraseV2Action.roll(Seat.a));
    expect(s.turnScore, 6);
    prev = s;
    s = t.apply(s, const PraseV2Action.roll(Seat.a));
    expect([s.die, s.bust, s.turn, s.saved], [1, true, Seat.b, 0]);
    expect(t.stateToJson(t.init(cfg, 6)).containsKey('saved'), isFalse);
    // Seed 2: A rolls 1, 1: only the first one is taken back.
    final b = t.init({...cfg, 'extraRollsA': 1}, 2);
    final afterA = t.apply(t.apply(b, const PraseV2Action.roll(Seat.a)), const PraseV2Action.roll(Seat.a));
    expect(afterA.turn, Seat.b);
  });

  testWidgets('tutorial: roll, then skip starts the real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PraseV2State state;
    final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true, noSwing: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PraseGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await settle(tester, 5);
    expect(find.text(tr('cs', MessageKey.praseT1)), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(tr('cs', MessageKey.praseRoll)));
    await settle(tester, defaultTuning.dice.rollMs ~/ 100 + 10);
    expect(find.text(tr('cs', MessageKey.praseT2)), findsOneWidget);
    expect(state.turnScore, 9);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.praseT2)), findsNothing);
    expect([state.score(Seat.a), state.turnScore, state.die], [0, 0, 0]); // a fresh game
    await settle(tester, 40);
  });
}
