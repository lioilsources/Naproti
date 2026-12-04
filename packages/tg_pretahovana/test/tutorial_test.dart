import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pretahovana/tg_pretahovana.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.pretahovana;
final rules = PretahovanaRules();
PretahovanaState initial() => rules.init(pretahovanaConfig(g), 1);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Offset halfOnScreen(Seat seat) {
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.tableAspect,
  ).table;
  return table.center + Offset(table.width * 0.3, (seat == Seat.a ? 1 : -1) * table.height * 0.3);
}

Future<PretahovanaState Function()> start(
  WidgetTester tester,
  SeatMode mode, {
  bool tutorial = false,
  Handicap handicap = Handicap.none,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PretahovanaState state;
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 2,
    tutorial: tutorial,
    handicap: handicap,
    game: GameId.pretahovana,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PretahovanaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/pretahovana/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('pretahovana', tutorials['pretahovana']!, PretahovanaTutorial(rules, s0.config), s0), isEmpty);
  });

  test('a tap pulls at once; the last step pulls the ribbon over A\'s line', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['pretahovana']!, PretahovanaTutorial(rules, s0.config), s0);
    run.playDemo();
    expect(run.state.rope, g.pull[0]);
    run
      ..next()
      ..next()
      ..next();
    expect(run.tryMove(const PretahovanaAction.tap(Seat.b)), isFalse);
    expect(run.tryMove(const PretahovanaAction.tap(Seat.a)), isTrue);
    expect(run.state.over, isTrue);
    expect(rules.result(run.state)!.winner, Seat.a);
  });

  testWidgets('the tutorial starts with the clock standing and can be skipped', (tester) async {
    final st = await start(tester, SeatMode.solo, tutorial: true);
    expect(find.text(tr('cs', MessageKey.pretahovanaT1)), findsOneWidget);
    expect(st().tick, g.windowTicks); // the demo tap and its window, nothing more
    expect(st().rope, g.pull[0]);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.pretahovanaT1)), findsNothing);
    expect(st().rope, 0);
    expect(st().tick, 0);
  });

  testWidgets('fair play: the helped seat pulls harder per tap', (tester) async {
    final st = await start(tester, SeatMode.naproti, handicap: const Handicap(a: 2));
    expect(st().config.pullOf(Seat.a), g.handicapPull[2]);
    expect(st().config.pullOf(Seat.b), g.pull[1]);
    final a = await tester.startGesture(halfOnScreen(Seat.a));
    final b = await tester.startGesture(halfOnScreen(Seat.b));
    await a.up();
    await b.up();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().rope, g.handicapPull[2] - g.pull[1]);
  });
}
