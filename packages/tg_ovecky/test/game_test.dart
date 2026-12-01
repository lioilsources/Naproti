import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_ovecky/tg_ovecky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<OveckyState Function()> start(WidgetTester tester, SeatMode mode, {bool tutorial = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late OveckyState state;
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 2,
    tutorial: tutorial,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: OveckyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of cell [sq] while the table tilts towards A (rules = physical, no flip).
Offset cellOnScreen(int sq) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    side / 8,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final view = GridBoardView(
    side,
    8,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera),
  );
  return view.screen(view.center(sq)) + Offset(0, top);
}

void main() {
  testWidgets('naproti: a sheep moves by two taps; a tap on an empty cell selects nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(cellOnScreen(40));
    await tester.pump();
    await tester.tapAt(cellOnScreen(58));
    await tester.pump();
    await tester.tapAt(cellOnScreen(49));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[49], 's');
    expect(st().turn, Seat.b);
  });

  testWidgets('solo: the wolf answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(cellOnScreen(62));
    await tester.pump();
    await tester.tapAt(cellOnScreen(55));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().plies, 1);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plies, 2);
    expect(st().turn, Seat.a);
  });

  testWidgets('tutorial: the guide shows, the player tries, then the real game starts', (tester) async {
    final st = await start(tester, SeatMode.solo, tutorial: true);
    final next = find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play);
    expect(find.text(tr('cs', MessageKey.oveckyT1)), findsOneWidget);
    expect(st().board[49], 's'); // the demo played during the start-up pumps
    await tester.tap(next);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.oveckyT2)), findsOneWidget);
    // Step 2: move any sheep.
    await tester.tapAt(cellOnScreen(56));
    await tester.pump();
    await tester.tapAt(cellOnScreen(49));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Step 3: the wolf demo, then on to step 4.
    expect(find.text(tr('cs', MessageKey.oveckyT3)), findsOneWidget);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(next);
    await tester.pump();
    // Step 4: a wrong try is ignored, the right one closes the wolf in.
    await tester.tapAt(cellOnScreen(21));
    await tester.pump();
    await tester.tapAt(cellOnScreen(12));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[21], 's');
    await tester.tapAt(cellOnScreen(21));
    await tester.pump();
    await tester.tapAt(cellOnScreen(14));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.tutorialDone)), findsOneWidget);
    await tester.tap(next);
    await tester.pump();
    expect(st().sheep, [56, 58, 60, 62]); // a fresh game
  });
}
