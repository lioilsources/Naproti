import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_bowling/tg_bowling.dart';

final g = defaultTuning.games.bowling;

BowlingTutorial adapter() => BowlingTutorial(BowlingTable(), bowlingTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/bowling/tutorial.yaml works on the real rules', () {
    final a = adapter();
    expect(checkTutorial('bowling', tutorials['bowling']!, a, a.table.start(a.config, 1)), isEmpty);
  });

  test('the demos knock pins, any roll of the child counts', () {
    final a = adapter();
    final run = TutorialRun(tutorials['bowling']!, a, a.table.start(a.config, 1));
    run.playDemo();
    expect(run.state.a.lastKnocked, greaterThan(0));
    run.next();
    expect(run.tryMove(BowlingV2Action.roll(Seat.b, g.laneW ~/ 2, g.laneW ~/ 2, 80)), isFalse); // not the child
    expect(run.tryMove(BowlingV2Action.roll(Seat.a, g.laneW ~/ 3, g.laneW, 30)), isTrue); // off, still a roll
    run.next();
    run.playDemo();
    expect(run.state.a.lastKnocked, 1); // the last pin fell: a spare
  });

  test('Fér hra: a bigger ball for one seat only', () {
    final none = List<int>.filled(g.scatter.length, 0);
    int knocked({int? ballRA}) {
      final t = BowlingTable();
      final c = BowlingV2Config.fromJson({...bowlingConfigJson(g, ballRA: ballRA), 'scatter': none});
      expect(c.b.ballR, g.ballR);
      final s = t.apply(t.start(c, 1), BowlingV2Action.roll(Seat.a, 30000, 30000, 80));
      return s.a.lastKnocked;
    }

    expect(knocked(ballRA: (g.ballR * 1.5).round()), greaterThan(knocked()));
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BowlingV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: BowlingGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.bowlingT1)), findsOneWidget);
    expect(state.a.rolls, hasLength(1)); // the demo rolled during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.bowlingT1)), findsNothing);
    expect(state.a.rolls, isEmpty); // a fresh game
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
