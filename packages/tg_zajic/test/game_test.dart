import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_zajic/tg_zajic.dart';

const screen = Size(400, 860);

/// A seed whose draw keeps rules seat A (hounds) at the physical bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<ZajicState Function()> start(WidgetTester tester, SeatMode mode, {bool tutorial = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late ZajicState state;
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
        child: ZajicGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of point [p] while the table tilts towards A (rules = physical, no flip).
Offset pointOnScreen(int p) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    side / 5,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final view = ZajicView(
    side,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera),
  );
  return view.screen(view.center(p)) + Offset(0, top);
}

Future<void> tap(WidgetTester tester, int p) async {
  await tester.tapAt(pointOnScreen(p));
  await tester.pump();
}

void main() {
  testWidgets('naproti: a hound moves by two taps; a tap on an empty point selects nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tap(tester, 4);
    await tap(tester, 10);
    await tap(tester, 8);
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[8], 'p');
    expect(st().board[10], '.');
    expect(st().turn, Seat.b);
  });

  testWidgets('solo: the guide answers as the hare', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tap(tester, 7);
    await tap(tester, 4);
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
    expect(find.text(tr('cs', MessageKey.zajicT1)), findsOneWidget);
    expect(st().board[8], 'p'); // the demo played during the start-up pumps
    await tester.tap(next);
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.zajicT2)), findsOneWidget);
    // Step 2: move any hound.
    await tap(tester, 7);
    await tester.tapAt(pointOnScreen(4));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Step 3: the hare demo, then on to step 4.
    expect(find.text(tr('cs', MessageKey.zajicT3)), findsOneWidget);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(next);
    await tester.pump();
    // Step 4: a wrong try is ignored, the right one closes the hare in.
    await tap(tester, 1);
    await tap(tester, 2);
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[1], 'p');
    await tap(tester, 5);
    await tester.tapAt(pointOnScreen(2));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.tutorialDone)), findsOneWidget);
    await tester.tap(next);
    await tester.pump();
    expect(st().hounds, [7, 9, 10]); // a fresh game
  });
}
