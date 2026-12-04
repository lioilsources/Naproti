import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pretahovana/tg_pretahovana.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.pretahovana;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PretahovanaState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PretahovanaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PretahovanaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// A point in the half of physical seat [seat] (rules = physical seats, no flip), between the line and the edge.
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

void main() {
  testWidgets('naproti: taps in the bottom half pull the rope towards A', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(find.text(tr('cs', MessageKey.pretahovanaPull)), findsNWidgets(2));
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(halfOnScreen(Seat.a));
      await tester.pump(const Duration(milliseconds: 120));
    }
    await tester.pump(const Duration(milliseconds: 250));
    expect(st().pullsA, greaterThan(0));
    expect(st().pullsB, 0);
    expect(st().rope, greaterThan(0));
  });

  testWidgets('naproti: both halves tap at once and the rope stays put', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    for (var i = 0; i < 3; i++) {
      final a = await tester.startGesture(halfOnScreen(Seat.a));
      final b = await tester.startGesture(halfOnScreen(Seat.b));
      await a.up();
      await b.up();
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(st().pullsA, st().pullsB);
    expect(st().pullsA, greaterThan(0));
    expect(st().rope, 0);
  });

  testWidgets('naproti: drumming faster than the cap counts only the cap per window', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    for (var i = 0; i < 6; i++) {
      await tester.tapAt(halfOnScreen(Seat.b));
    }
    expect(st().tapsB, g.cap);
  });

  testWidgets('solo: the guide pulls on its own', (tester) async {
    final st = await start(tester, SeatMode.solo);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().pullsB, greaterThan(0));
    expect(st().pullsA, 0);
  });
}
