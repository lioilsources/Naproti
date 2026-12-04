import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_krtek/src/field.dart';
import 'package:tg_krtek/tg_krtek.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.krtek;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KrtekV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KrtekV2State state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: KrtekGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of hole [i] in the half of physical seat [seat] (rules = physical seats, no flip).
Offset holeOnScreen(Seat seat, int i, {required bool turnTop}) {
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.tableAspect,
  ).table;
  return table.topLeft + KrtekField(table.size, holes: g.holes, turnTop: turnTop).centre(seat, i);
}

/// Pumps short frames until a mole is out in seat A's half (the pop-ups are the same for both).
Future<int> waitForMole(WidgetTester tester, KrtekV2State Function() st) async {
  for (var i = 0; i < 80 && st().targets(Seat.a).isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  return st().targets(Seat.a).first;
}

void main() {
  testWidgets('naproti: both whack the same mole in their own half at once', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(find.text(tr('cs', MessageKey.krtekWhack)), findsNWidgets(2));
    final hole = await waitForMole(tester, st);
    expect(st().holesB[hole].kind, st().holesA[hole].kind);
    final a = await tester.startGesture(holeOnScreen(Seat.a, hole, turnTop: true));
    final b = await tester.startGesture(holeOnScreen(Seat.b, hole, turnTop: true));
    await a.up();
    await b.up();
    await tester.pump();
    expect(st().hitsA, 1);
    expect(st().hitsB, 1);
    expect(st().scoreA, st().scoreB);
    expect(st().holesA[hole].kind, '');
  });

  testWidgets('naproti: a tap on the grass between holes does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await waitForMole(tester, st);
    final before = st().toJson();
    // Left of the first column, more than half a cell from any hole.
    await tester.tapAt(Offset(4, holeOnScreen(Seat.a, 3, turnTop: true).dy));
    await tester.pump();
    expect(st().hitsA + st().hitsB, 0);
    expect(st().toJson()['score'], before['score']);
  });

  testWidgets('solo: time runs and the guide whacks moles in its half', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().tick, greaterThan(t0 + 120));
    expect(st().hitsB, greaterThan(0));
    expect(st().hitsA, 0);
  });
}
