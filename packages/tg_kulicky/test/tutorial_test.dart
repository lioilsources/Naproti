import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kulicky/tg_kulicky.dart';

final g = defaultTuning.games.kulicky;

KulickyTutorial adapter() => KulickyTutorial(KulickyTable(), kulickyTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/kulicky/tutorial.yaml works on the real rules', () {
    final a = adapter();
    final s0 = a.table.start(a.config, 1);
    expect(checkTutorial('kulicky', tutorials['kulicky']!, a, s0), isEmpty);
  });

  test('the demo lands in the hole and any shot of the child counts', () {
    final a = adapter();
    final run = TutorialRun(tutorials['kulicky']!, a, a.table.start(a.config, 1));
    run.playDemo();
    expect(run.state.shot(Seat.a).inHole, isTrue);
    run.next();
    expect(run.tryMove(const KulickyV2Action(Seat.b, 0, 0, 1)), isFalse); // not the child's seat
    expect(run.tryMove(const KulickyV2Action(Seat.a, 123, -40, 1)), isTrue); // far off, still a shot
    run.next();
    run.playDemo();
    expect(run.state.pts(Seat.b), g.closerPoints); // the closer marble took the point
  });

  test('Fér hra: a bigger hole counts only for its seat', () {
    final t = KulickyTable();
    final none = List<int>.filled(g.scatter.length, 0);
    var s = t.start(
      kulickyConfigOf(g, scatterA: none, scatterB: none),
      1,
      holeRA: g.holeR * 2,
    );
    s = t.apply(s, KulickyV2Action(Seat.a, g.holeR + 5, 0, 1));
    expect(s.shot(Seat.a).inHole, isTrue);
    s = t.apply(s, KulickyV2Action(Seat.b, g.holeR + 5, 0, 1));
    expect(s.shot(Seat.b).inHole, isFalse);
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KulickyV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KulickyGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.kulickyT1)), findsOneWidget);
    expect(state.shot(Seat.a).inHole, isTrue); // the demo played during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.kulickyT1)), findsNothing);
    expect(state.round, 1); // a fresh game
  });
}
