import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_posuvne/tg_posuvne.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.posuvne;
final rules = PosuvneTable();
PosuvneTableState initial() => rules.init(posuvneConfig(g, g.naprotiLevel), 1);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Offset cellOnScreen(Seat seat, int index, {required bool turned}) {
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.aspect,
  );
  final size = layout.table.size;
  final board = posuvneBoardRect(size, seat, turned: turned, share: g.boardShare);
  var local = posuvneCellCentre(board, g.size, index);
  if (seat == Seat.b && turned) local = SeatTransform(size).map(local, Seat.b);
  return layout.table.topLeft + local;
}

Future<PosuvneTableState Function()> start(
  WidgetTester tester,
  SeatMode mode, {
  bool tutorial = false,
  Handicap handicap = Handicap.none,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PosuvneTableState state;
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 2,
    tutorial: tutorial,
    handicap: handicap,
    game: GameId.posuvne,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PosuvneGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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
  test('content/games/posuvne/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('posuvne', tutorials['posuvne']!, PosuvneTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the third step solves the picture with the last tile only', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['posuvne']!, PosuvneTutorial(rules, s0.config), s0)
      ..next()
      ..next();
    expect(run.tryMove(const PosuvneTableAction(Seat.a, 5)), isFalse); // legal, but not the last tile
    expect(run.tryMove(const PosuvneTableAction(Seat.a, 8)), isTrue);
    expect(run.state.winner, Seat.a);
  });

  testWidgets('the tutorial starts, a slide plays, and it can be skipped', (tester) async {
    final st = await start(tester, SeatMode.solo, tutorial: true);
    final next = find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play);
    expect(find.text(tr('cs', MessageKey.posuvneT1)), findsOneWidget);
    expect(st().movesA, 1); // the guide's demo slide
    await tester.tap(next);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.posuvneT2)), findsOneWidget);
    await tester.tapAt(cellOnScreen(Seat.a, 1, turned: false)); // tile 2 above the gap
    await tester.pump();
    expect(st().movesA, 1);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.posuvneT3)), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.posuvneT3)), findsNothing);
    expect(st().movesA, 0);
  });

  testWidgets('fair play: the stronger seat starts delay_ms later', (tester) async {
    // B is helped by 3 levels: A (the stronger) waits delay_ms[3].
    final st = await start(tester, SeatMode.naproti, handicap: const Handicap(b: 3));
    final s0 = st();
    final gap = s0.tilesA.indexOf(0);
    final cell = s0.tilesA.indexOf(movableTiles(s0.tilesA, g.size).first);
    await tester.tapAt(cellOnScreen(Seat.a, cell, turned: true));
    await tester.pump();
    expect(st().movesA, 0);
    await tester.tapAt(cellOnScreen(Seat.b, cell, turned: true));
    await tester.pump();
    expect(st().movesB, 1);
    for (var i = 0; i < defaultTuning.handicap.postreh.delayMs[3] ~/ 100 + 2; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tapAt(cellOnScreen(Seat.a, cell, turned: true));
    await tester.pump();
    expect(st().movesA, 1);
    expect(st().tilesA[gap], isNot(0));
  });
}
