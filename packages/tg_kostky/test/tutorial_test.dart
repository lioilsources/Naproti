import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kostky/tg_kostky.dart';

import 'game_test.dart' show screen, seedWhereAStarts, settle;
import 'table_rules_test.dart' show cfg;

Future<KostkyV2State Function()> _pump(WidgetTester tester, TableSetup setup) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KostkyV2State state;
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: KostkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  return () => state;
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/kostky/tutorial.yaml works on the real rules (through the adapter)', () {
    final t = KostkyTable();
    final s0 = t.start(KostkyConfig.fromTuning(defaultTuning.games.kostky), 1);
    expect(checkTutorial('kostky', tutorials['kostky']!, KostkyTutorial(t), s0), isEmpty);
  });

  test('Fér hra: extra rolls per turn for one seat only, the AI uses them too, v2 games read the same', () {
    final t = KostkyTable();
    var s = t.init({...cfg, 'extraRollsA': 2}, 1);
    expect(t.maxRolls(Seat.a), 5);
    expect(t.maxRolls(Seat.b), 3);
    for (var i = 0; i < 5; i++) {
      s = t.apply(s, KostkyV2Action.roll(Seat.a, i == 0 ? const [] : const [0]));
    }
    expect(s.rolls, 5);
    expect(t.stateToJson(s)['extra'], 2);
    expect(t.legalActions(s, Seat.a).where((a) => a.isRoll), isEmpty);
    expect(() => t.apply(s, const KostkyV2Action.roll(Seat.a, [0])), throwsA(isA<IllegalAction>()));
    s = t.apply(s, const KostkyV2Action.score(Seat.a, 12));
    expect(s.rolls, 0);
    for (var i = 0; i < 3; i++) {
      s = t.apply(s, KostkyV2Action.roll(Seat.b, i == 0 ? const [] : const [0]));
    }
    expect(t.legalActions(s, Seat.b).where((a) => a.isRoll), isEmpty);
    expect(t.stateToJson(t.init(cfg, 1)).containsKey('extra'), isFalse);
  });

  testWidgets('tutorial: the hare rolls, the player rolls, skip starts the real game', (tester) async {
    final st = await _pump(
      tester,
      TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true, noSwing: true),
    );
    await settle(tester, 9 + defaultTuning.dice.rollMs ~/ 100 + 2);
    expect(find.text(tr('cs', MessageKey.kostkyT1)), findsOneWidget);
    expect(st().turn, Seat.b);
    expect(st().rolls, 1); // the hare's demo roll
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.kostkyT2)), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(tr('cs', MessageKey.kostkyRoll, {'n': 3})));
    await settle(tester, defaultTuning.dice.rollMs ~/ 100 + 10);
    expect(find.text(tr('cs', MessageKey.kostkyT3)), findsOneWidget);
    expect(st().dice, [6, 6, 2, 6, 3]);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.kostkyT3)), findsNothing);
    expect(st().rolls, 0);
    expect(st().dice, isEmpty); // a fresh game
    await settle(tester, 40);
  });

  testWidgets('Fér hra: the helped seat sees one roll more on its button', (tester) async {
    await _pump(
      tester,
      TableSetup(
        tuning: defaultTuning,
        locale: 'cs',
        mode: SeatMode.naproti,
        seed: seedWhereAStarts(),
        noSwing: true,
        handicap: const Handicap(a: 2),
      ),
    );
    await settle(tester, 30);
    final n = 3 + defaultTuning.handicap.dice.extraRolls[2];
    expect(find.bySemanticsLabel(tr('cs', MessageKey.kostkyRoll, {'n': n})), findsOneWidget);
  });
}
