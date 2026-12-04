import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_mankala/tg_mankala.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<MankalaState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late MankalaState state;
  // Without the seesaw the flat table is the table box itself.
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 2,
    noSwing: true,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MankalaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester, 30);
  return () => state;
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen centre of [cell] (rules seat A at the bottom, flat table).
Offset cellOnScreen(int cell) {
  final t = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: defaultTuning.games.mankala.aspect,
  ).table;
  final colW = t.width / 8;
  final p = cell < 6 ? Offset(colW * (cell + 1.5), t.height * 0.74) : Offset(colW * (13 - cell + 0.5), t.height * 0.26);
  return t.topLeft + p;
}

void main() {
  testWidgets('naproti: a tap on an own pit sows; the last stone home gives another turn', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    // B's pit and an empty table spot do nothing.
    await tester.tapAt(cellOnScreen(9));
    await tester.pump();
    expect(st().plies, 0);
    await tester.tapAt(cellOnScreen(2));
    await tester.pump();
    expect(st().pits, [4, 4, 0, 5, 5, 5, 1, 4, 4, 4, 4, 4, 4, 0]);
    expect(st().turn, Seat.a);
    // The empty pit cannot be played; during the sowing the table takes no touch.
    await tester.tapAt(cellOnScreen(5));
    await tester.pump();
    expect(st().plies, 1);
    await settle(tester);
    await tester.tapAt(cellOnScreen(5));
    await tester.pump();
    expect(st().plies, 2);
    expect(st().turn, Seat.b);
    await settle(tester, 25);
    await tester.tapAt(cellOnScreen(9));
    await tester.pump();
    expect(st().plies, 3);
    await settle(tester, 25);
  });

  testWidgets('solo: the guide answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(cellOnScreen(0));
    await tester.pump();
    expect(st().plies, 1);
    expect(st().turn, Seat.b);
    await settle(tester, 80);
    expect(st().plies, greaterThanOrEqualTo(2));
  });
}
