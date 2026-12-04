import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_hokej/tg_hokej.dart';

const screen = Size(400, 860);

/// The guide's skip button in the tutorial apron.
final skipButton = find.descendant(
  of: find.byType(GuideSay),
  matching: find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no),
);

HokejV2Config plainConfig({int? malletB}) {
  final g = defaultTuning.games.hokej;
  return HokejV2Config(HokejConfig.fromTuning(g, 1), speedA: g.malletSpeed, speedB: g.malletSpeed, malletB: malletB);
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/hokej/tutorial.yaml works on the real rules', () {
    final table = HokejTable();
    final s0 = table.start(plainConfig());
    expect(checkTutorial('hokej', tutorials['hokej']!, HokejTutorial(table, s0.config), s0), isEmpty);
  });

  test('the demo shot scores, the guard step stops the puck', () {
    final table = HokejTable();
    final s0 = table.start(plainConfig());
    final ad = HokejTutorial(table, s0.config);
    final run = TutorialRun(tutorials['hokej']!, ad, s0)..playDemo();
    expect(run.state.goalsA, 1);
    run
      ..next()
      ..next();
    final away = ad.demo(const {'by': 'a', 'at': 'left'}, run.state);
    expect(ad.legal(run.state), contains(away));
    expect(run.tryMove(away), isFalse); // the left corner is not in front of the goal
    final goal = ad.demo(const {'by': 'a', 'at': 'goal'}, run.state);
    expect(run.tryMove(goal), isTrue);
    expect(run.state.goalsB, 0);
  });

  test('fair play: each seat has its own mallet radius', () {
    final c = plainConfig(malletB: 230);
    expect(c.malletOf(Seat.a), c.base.malletR);
    expect(c.malletOf(Seat.b), 230);
    // A puck resting just beside B's mallet touches a full mallet but not the small one.
    final table = HokejTable();
    for (final (mallet, touched) in [(null, true), (230, false)]) {
      final s0 = table.start(plainConfig(malletB: mallet));
      final b = s0.b;
      final ad = HokejTutorial(table, s0.config);
      final s = ad.setup({
        'puck': [b.x + s0.config.base.puckR + 300, b.y],
        'b': [b.x, b.y],
      });
      final next = table.apply(s, const HokejV2Action.tick(1));
      expect(next.puck.x != s.puck.x || next.puck.y != s.puck.y, touched, reason: 'mallet $mallet');
    }
  });

  testWidgets('tutorial: the guide starts it and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late HokejV2State state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      seed: 1,
      aiLevel: 2,
      tutorial: true,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: HokejGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.hokejT1)), findsOneWidget);
    expect(state.goalsA, 1); // the guide's demo shot
    await tester.tap(skipButton);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.hokejT1)), findsNothing);
    expect(state.goalsA + state.goalsB, 0);
  });
}
