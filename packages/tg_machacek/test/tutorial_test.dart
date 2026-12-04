import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_machacek/tg_machacek.dart';

import 'game_test.dart' show onScreen, screen, seedWhereAStarts, settle;

final _layout = TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: 0.72,
);
final _table = MachacekTableLayout(_layout.table.size);

Future<MachacekState Function()> _pump(WidgetTester tester, TableSetup setup) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late MachacekState state;
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MachacekGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  return () => state;
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/machacek/tutorial.yaml works on the real rules', () {
    final rules = MachacekRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('machacek', tutorials['machacek']!, MachacekTutorial(rules, s0.config), s0), isEmpty);
  });

  test('Fér hra: the helped holder may roll again under the cup, once per extra roll', () {
    final rules = MachacekRules();
    var s = rules.init({'extraRollsA': 1}, 3);
    s = rules.apply(s, const MachacekAction(Seat.a, MachacekOp.roll));
    expect(rules.legalActions(s, Seat.a).last, const MachacekAction(Seat.a, MachacekOp.roll));
    final prev = s;
    s = rules.apply(s, const MachacekAction(Seat.a, MachacekOp.roll));
    expect([s.phase, s.rerolls, s.claim], [MachacekPhase.claim, 1, 0]);
    expect(rules.events(prev, const MachacekAction(Seat.a, MachacekOp.roll), s).single.detail, 'again');
    expect(rules.legalActions(s, Seat.a).any((a) => a.op == MachacekOp.roll), isFalse);
    s = rules.apply(s, const MachacekAction(Seat.a, MachacekOp.claim, 41));
    s = rules.apply(s, const MachacekAction(Seat.b, MachacekOp.believe));
    s = rules.apply(s, const MachacekAction(Seat.b, MachacekOp.roll));
    // Seat B has no extra roll; the state shows `rerolls` only with extra rolls in the config.
    expect(rules.legalActions(s, Seat.b).any((a) => a.op == MachacekOp.roll), isFalse);
    expect(rules.stateToJson(s).containsKey('rerolls'), isTrue);
    expect(rules.stateToJson(rules.init(const {}, 3)).containsKey('rerolls'), isFalse);
  });

  testWidgets('tutorial: roll the cup, then skip starts the real game', (tester) async {
    final st = await _pump(
      tester,
      TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.machacekT1)), findsOneWidget);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.a, turned: false));
    await tester.pump();
    expect(st().phase, MachacekPhase.claim);
    await settle(tester, defaultTuning.dice.rollMs + 1000);
    expect(find.text(tr('cs', MessageKey.machacekT2)), findsOneWidget);
    expect(st().roll, 42); // the step's fixed dice
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.machacekT2)), findsNothing);
    expect([st().phase, st().turns], [MachacekPhase.roll, 0]); // a fresh game
    await settle(tester, 4000);
  });

  testWidgets('Fér hra: the helped holder taps the small cup to roll again', (tester) async {
    final st = await _pump(
      tester,
      TableSetup(
        tuning: defaultTuning,
        locale: 'cs',
        mode: SeatMode.naproti,
        seed: seedWhereAStarts(),
        handicap: const Handicap(a: 1),
      ),
    );
    await settle(tester, 4000);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.a));
    await settle(tester, defaultTuning.dice.rollMs + 300);
    expect([st().phase, st().rerolls], [MachacekPhase.claim, 0]);
    await tester.tapAt(onScreen(_table.rerollButton.center, Seat.a));
    await settle(tester, defaultTuning.dice.rollMs + 300);
    expect([st().phase, st().rerolls], [MachacekPhase.claim, defaultTuning.handicap.dice.extraRolls[1]]);
  });
}
