import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_zebriky/tg_zebriky.dart';

Map<String, Object?> config(int faces) {
  final g = defaultTuning.games.zebriky;
  return {
    'faces': faces,
    'bounce': g.bounce,
    'layouts': [g.layout1, g.layout2, g.layout3],
  };
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  for (final faces in [4, 6, 8]) {
    test('content/games/zebriky/tutorial.yaml works on the real rules with a d$faces', () {
      final rules = ZebrikyRules();
      final s0 = rules.init(config(faces), 1);
      expect(checkTutorial('zebriky', tutorials['zebriky']!, ZebrikyTutorial(rules, s0.config), s0), isEmpty);
    });
  }

  test('the setup fixes the roll: ladder, snake and the finish happen every time', () {
    final rules = ZebrikyRules();
    final s0 = rules.init(config(6), 1);
    final run = TutorialRun(tutorials['zebriky']!, ZebrikyTutorial(rules, s0.config), s0);
    run.next();
    expect(run.tryMove(const ZebrikyAction.roll(Seat.a)), isTrue);
    expect(run.state.pos[0], 14); // 1 + 3 = 4, the ladder to 14
    run.next();
    run.playDemo();
    expect(run.state.pos[1], 7); // 16 + 2 = 18, the snake to 7
    run.next();
    expect(run.tryMove(const ZebrikyAction.roll(Seat.a)), isTrue);
    expect(run.state.winner, Seat.a);
  });

  testWidgets('the tutorial starts with the guide and can be skipped', (tester) async {
    const screen = Size(400, 860);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ZebrikyState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
      game: GameId.zebriky,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ZebrikyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tr('cs', MessageKey.zebrikyT1)), findsOneWidget);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.pos[0], 3); // the guide's demo roll
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no).first);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.zebrikyT1)), findsNothing);
    expect(state.pos, [0, 0]); // a fresh game
    expect(state.plies, 0);
  });
}
