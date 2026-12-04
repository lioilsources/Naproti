import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_minigolf/tg_minigolf.dart';

final g = defaultTuning.games.minigolf;

MinigolfTutorial adapter() => MinigolfTutorial(MinigolfTable(), minigolfTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/minigolf/tutorial.yaml works on the real rules', () {
    final a = adapter();
    expect(checkTutorial('minigolf', tutorials['minigolf']!, a, a.table.start(a.config, 1)), isEmpty);
  });

  test('the demos drop and splash as the guide says; any putt of the child counts', () {
    final a = adapter();
    final run = TutorialRun(tutorials['minigolf']!, a, a.table.start(a.config, 1));
    run.playDemo();
    expect(run.state.last, 'cup');
    run.next();
    final tee = run.state.a;
    expect(run.tryMove(MinigolfV2Action.putt(Seat.b, tee.x, tee.y + 1000, 50)), isFalse); // not the child's seat
    expect(run.tryMove(MinigolfV2Action.putt(Seat.a, tee.x + 3000, tee.y + 1000, 17)), isTrue); // any putt
    run.next();
    run.playDemo();
    expect(run.state.last, 'water');
    expect(run.state.a.strokes, 2); // the splash costs a stroke
  });

  test('Fér hra: a bigger cup counts only for its seat', () {
    final t = MinigolfTable();
    final c = MinigolfTableConfig.fromTuning(g, scatterA: 0, scatterB: 0, cupRA: g.cupR * 2);
    expect([c.cupROf(Seat.a), c.cupROf(Seat.b)], [g.cupR * 2, g.cupR]);
    final h = c.hole(1);
    // Both balls roll straight up 1.5 cup radii beside the cup: in for A's bigger cup, past it for B.
    final off = g.cupR * 3 ~/ 2;
    final s0 = t.start(c, 1);
    final ball = s0.a.copyWith(x: h.cx + off, y: h.cy - 40000);
    final s = s0.copyWith(a: ball, b: ball);
    expect(t.apply(s, MinigolfV2Action.putt(Seat.a, h.cx + off, h.cy, 36)).last, 'cup');
    expect(t.apply(s.copyWith(turn: Seat.b), MinigolfV2Action.putt(Seat.b, h.cx + off, h.cy, 36)).last, 'rest');
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late MinigolfV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MinigolfGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.minigolfT1)), findsOneWidget);
    expect(state.last, 'cup'); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.minigolfT1)), findsNothing);
    expect([state.hole, state.a.strokes, state.last], [1, 0, '']); // a fresh game
  });
}
