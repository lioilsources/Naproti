import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sipky/tg_sipky.dart';

final g = defaultTuning.games.sipky;

SipkyTutorial adapter() => SipkyTutorial(SipkyTable(), sipkyTutorialConfig(g));

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/sipky/tutorial.yaml works on the real rules', () {
    final a = adapter();
    expect(checkTutorial('sipky', tutorials['sipky']!, a, a.table.start(a.config, 1)), isEmpty);
  });

  test('the demos do what the guide says: bull, finish on zero, bust', () {
    final a = adapter();
    final run = TutorialRun(tutorials['sipky']!, a, a.table.start(a.config, 1));
    run.playDemo();
    expect(run.state.lastHit.points, 50);
    run.next();
    expect(run.tryMove(const SipkyV2Action(Seat.b, 0, 0)), isFalse); // not the child's seat
    expect(run.tryMove(const SipkyV2Action(Seat.a, 2000, 2000)), isTrue); // off the board, still a dart
    run.next();
    run.playDemo();
    expect(run.state.a, 0);
    expect(run.state.over, isTrue);
    run.next();
    run.playDemo();
    expect(run.state.a, 10); // bust: the score goes back
    expect(run.state.turn, Seat.b);
  });

  test('Fér hra: lower scatter of a seat keeps its darts closer to the aim', () {
    final t = SipkyTable();
    var s = t.start(SipkyV2Config.fromTuning(g, scatterA: 0, scatterB: g.playerScatter), 1);
    s = t.apply(s, const SipkyV2Action(Seat.a, 0, 0));
    expect(s.lastHit.points, 50);
  });

  testWidgets('tutorial starts with the guide and can be skipped', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late SipkyV2State state;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SipkyGame(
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
    expect(find.text(tr('cs', MessageKey.sipkyT1)), findsOneWidget);
    expect(state.lastHit.points, 50); // the demo dart flew during the start-up pumps
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.sipkyT1)), findsNothing);
    expect(state.a, g.tableStart); // a fresh game
  });
}
