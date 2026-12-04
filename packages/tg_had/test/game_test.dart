import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_had/tg_had.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

/// Pumps through the draw (rules seat A at the bottom) and a few snake steps.
Future<HadV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late HadV2State state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: HadGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.had;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.w / g.h,
  ).table;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('naproti: both apron pads steer at once, each relative to its player', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final pa = tester.getCenter(find.byKey(const ValueKey('had-pad-a')));
    final pb = tester.getCenter(find.byKey(const ValueKey('had-pad-b')));
    final a = await tester.startGesture(pa - const Offset(15, 0));
    final b = await tester.startGesture(pb + const Offset(15, 0));
    // A swipes to its right (screen right); B swipes to its own right, which is screen left.
    await a.moveTo(pa + const Offset(15, 0));
    await b.moveTo(pb - const Offset(15, 0));
    await settle(tester);
    expect(st().a.next, 1);
    expect(st().b!.next, 3);
    await a.up();
    await b.up();
  });

  testWidgets('naproti: swipes in each half of the field turn that seat only', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final t = tableRect();
    final ya = t.bottom - t.height * 0.2, yb = t.top + t.height * 0.2;
    final a = await tester.startGesture(Offset(t.center.dx + 20, ya));
    final b = await tester.startGesture(Offset(t.center.dx - 20, yb));
    await a.moveTo(Offset(t.center.dx - 20, ya));
    await b.moveTo(Offset(t.center.dx + 20, yb));
    await settle(tester);
    // Screen left is rules left (3) for A's snake; B's screen-right swipe is rules right (1).
    expect(st().a.next, 3);
    expect(st().b!.next, 1);
    await a.up();
    await b.up();
  });

  testWidgets('solo: the guide has no pad and steers its snake by itself', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(find.byKey(const ValueKey('had-pad-b')), findsNothing);
    expect(find.byKey(const ValueKey('had-pad-a')), findsOneWidget);
    final b0 = st().b!.head;
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().b!.head, isNot(b0));
    expect(st().b!.crash, isFalse);
  });
}
