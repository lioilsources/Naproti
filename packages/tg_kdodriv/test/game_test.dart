import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kdodriv/tg_kdodriv.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.kdodriv;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KdodrivState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KdodrivState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: KdodrivGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: g.tableAspect,
).table;

/// Screen point of [pick] in the half of physical seat [seat] (rules = physical seats, no flip).
Offset pickOnScreen(KdodrivState s, Seat seat, int pick, {bool turnTop = true}) {
  final table = tableRect();
  return table.topLeft + KdodrivField(table.size, turnTop: turnTop).pickCentre(seat, s, pick);
}

/// Pumps short frames until the challenge shows.
Future<KdodrivState> waitForGo(WidgetTester tester, KdodrivState Function() st) async {
  for (var i = 0; i < 80 && !st().go; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return st();
}

void main() {
  testWidgets('naproti: a tap before the challenge shows gives the point away', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s0 = st();
    expect(s0.ready, isTrue);
    await tester.tapAt(pickOnScreen(s0, Seat.a, 0));
    await tester.pump();
    expect(st().outcome, 'early');
    expect(st().lastSeat, Seat.a);
    expect(st().scoreB, 1);
    expect(st().scoreA, 0);
    expect(find.text(tr('cs', MessageKey.kdodrivEarly)), findsOneWidget);
  });

  testWidgets('naproti: the top seat taps the right pick on its turned copy', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s = await waitForGo(tester, st);
    expect(s.go, isTrue);
    await tester.tapAt(pickOnScreen(s, Seat.b, s.answer));
    await tester.pump();
    expect(st().outcome, 'win');
    expect(st().lastSeat, Seat.b);
    expect(st().scoreB, 1);
  });

  testWidgets('naproti: a tap beside every target does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final table = tableRect();
    await tester.tapAt(Offset(table.left + 2, table.top + table.height * 0.75));
    await tester.pump();
    expect(st().scoreA + st().scoreB, 0);
    expect(st().done, isFalse);
  });

  testWidgets('solo: time runs and the guide takes the rounds', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().tick, greaterThan(t0 + 50));
    expect(st().scoreA + st().scoreB, greaterThan(0));
    expect(st().lastSeat, Seat.b);
  });
}
