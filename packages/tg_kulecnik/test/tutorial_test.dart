import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kulecnik/tg_kulecnik.dart';

final g = defaultTuning.games.kulecnik;

KulecnikTutorial adapter() => KulecnikTutorial(KulecnikTable(), kulecnikTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/kulecnik/tutorial.yaml works on the real rules', () {
    final a = adapter();
    expect(checkTutorial('kulecnik', tutorials['kulecnik']!, a, a.table.start(a.config)), isEmpty);
  });

  test('the demos pot what the guide says and any shot of the child counts', () {
    final a = adapter();
    final run = TutorialRun(tutorials['kulecnik']!, a, a.table.start(a.config));
    run.playDemo();
    expect(run.state.inner.last.pots, [1]);
    expect(run.state.inner.last.foul, isFalse);
    run.next();
    expect(run.tryMove(const KulecnikV2Action.shot(Seat.b, 0, 0, 50)), isFalse); // not the child's seat
    expect(run.tryMove(const KulecnikV2Action.shot(Seat.a, 0, 0, 20)), isTrue); // a soft shot anywhere
    run.next();
    run.playDemo();
    expect(run.state.over, isTrue); // the eight after the own group: A wins
    expect(a.table.result(run.state)!.winner, Seat.a);
  });

  test('Fér hra: bigger pockets count only for the helped seat', () {
    final t = KulecnikTable();
    final c = KulecnikV2Config.fromJson(kulecnikConfigJson(g, pocketPmA: 1500));
    expect(c.shotConfig(Seat.a).pocket(0).r, g.pockets[2] * 1500 ~/ 1000);
    expect(c.shotConfig(Seat.b).pocket(0).r, g.pockets[2]);
    expect(identical(c.shotConfig(Seat.b), c.base), isTrue);
    // A straight shot that stops just short of the side pocket: in for A (bigger pockets), not for B.
    final tut = KulecnikTutorial(t, c);
    KulecnikV2State lesson(String turn) => tut.setup({
      'cue': [49500, 94000],
      'balls': [
        [1, 80000, 94000],
      ],
      'turn': turn,
    });
    expect(t.apply(lesson('a'), const KulecnikV2Action.shot(Seat.a, 80000, 94000, 50)).inner.last.pots, [1]);
    expect(t.apply(lesson('b'), const KulecnikV2Action.shot(Seat.b, 80000, 94000, 50)).inner.last.pots, isEmpty);
    // Without a handicap the table plays exactly as the vendored rules.
    final plain = KulecnikV2Config.fromJson(kulecnikConfigJson(g));
    final s = t.start(plain);
    final shot = KulecnikV2Action.shot(Seat.a, s.balls[1].x, s.balls[1].y, 100);
    expect(t.apply(s, shot).toJson(), KulecnikV2State(plain, t.rules.apply(s.inner, shot.inner)).toJson());
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KulecnikV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KulecnikGame(
            setup: TableSetup(tuning: defaultTuning, locale: 'cs', mode: SeatMode.solo, tutorial: true),
            onExit: () {},
            onState: (s) => state = s,
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.kulecnikT1)), findsOneWidget);
    expect(state.balls.where((b) => b.on).length, lessThanOrEqualTo(2)); // the lesson's small table
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.kulecnikT1)), findsNothing);
    expect(state.shots, 0); // a fresh game: the break is next
    expect(state.balls.where((b) => b.on).length, 16);
  });
}
