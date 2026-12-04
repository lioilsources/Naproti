import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_krtek/tg_krtek.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.krtek;
final rules = KrtekTable();
KrtekV2State initial() => rules.init(krtekConfig(g, g.level), 1);

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/krtek/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('krtek', tutorials['krtek']!, KrtekTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the bomb step: whacking the bomb is refused, the mole scores', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['krtek']!, KrtekTutorial(rules, s0.config), s0);
    while (run.index < run.script.steps.length - 1) {
      run.next();
    }
    expect(run.tryMove(const KrtekV2Action.hit(Seat.a, 4)), isFalse);
    expect(run.state.scoreA, 0);
    expect(run.tryMove(const KrtekV2Action.hit(Seat.a, 2)), isTrue);
    expect(run.state.scoreA, g.points);
  });

  test('fair play: a held-back mole is underground for its seat only (spec v3)', () {
    var s = rules.init({
      ...krtekConfig(g, 2),
      'delay': [0, 18],
    }, 3);
    final up = s.config.upTicks;
    s = rules.apply(s, KrtekV2Action.tick(g.firstSpawn));
    final hole = s.holesA.indexWhere((h) => h.kind.isNotEmpty);
    expect(s.shown(Seat.a, hole), isTrue);
    expect(s.shown(Seat.b, hole), isFalse);
    expect(s.seen(Seat.b, hole).kind, '');
    expect(s.holesB[hole].left, up + 18);
    // A whack into the hidden mole does nothing.
    expect(rules.apply(s, KrtekV2Action.hit(Seat.b, hole)).toJson(), s.toJson());
    s = rules.apply(s, const KrtekV2Action.tick(18));
    expect(s.shown(Seat.b, hole), isTrue);
    expect(s.holesB[hole].left, up);
  });

  testWidgets('the tutorial starts frozen, then can be skipped into a real game', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KrtekV2State state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      aiLevel: 2,
      tutorial: true,
      game: GameId.krtek,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KrtekGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.krtekT1)), findsOneWidget);
    expect(state.tick, 0); // no ticks during the tutorial
    expect(state.hitsA, 1); // the guide's demo whack
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.krtekT1)), findsNothing);
    expect(state.hitsA, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.tick, greaterThan(0));
  });
}
