import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_cara/tg_cara.dart';

final g = defaultTuning.games.cara;

CaraTutorial adapter() => CaraTutorial(CaraTable(), caraTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/cara/tutorial.yaml works on the real rules', () {
    final a = adapter();
    final s0 = a.table.start(a.config, 1);
    expect(checkTutorial('cara', tutorials['cara']!, a, s0), isEmpty);
  });

  test('the demos show a burnt coin and a coin on the line; any throw of the child counts', () {
    final a = adapter();
    final run = TutorialRun(tutorials['cara']!, a, a.table.start(a.config, 1));
    run.playDemo();
    expect(run.state.coinOf(Seat.a).y, -20);
    run.next();
    expect(run.tryMove(const CaraV2Action(Seat.b, -10)), isFalse); // not the child's seat
    expect(run.tryMove(const CaraV2Action(Seat.a, 40)), isTrue); // over the line, still a throw
    run.next();
    run.playDemo();
    expect(run.state.coinOf(Seat.b).burnt, isTrue);
    expect(run.state.pointsOf(Seat.a), g.roundPoints);
    run.next();
    run.playDemo();
    expect(run.state.pointsOf(Seat.b), g.linePoints);
  });

  test('Fér hra: lineTolA puts a near coin of A on the line, B keeps the exact line', () {
    final t = CaraTable();
    final c = CaraV2Config.fromTuning(g, scatterA: 0, scatterB: 0, lineTolA: 5, lineTolB: 0);
    var s = t.start(c, 1);
    s = t.apply(s, const CaraV2Action(Seat.a, -4));
    expect(s.coinOf(Seat.a).y, 0);
    s = t.apply(s, const CaraV2Action(Seat.b, -4));
    expect(s.coinOf(Seat.b).y, -4);
    expect(s.pointsOf(Seat.a), g.linePoints);
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late CaraV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CaraGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.caraT1)), findsOneWidget);
    expect(state.coinOf(Seat.a).y, -20); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.caraT1)), findsNothing);
    expect(state.round, 1); // a fresh game
  });
}
