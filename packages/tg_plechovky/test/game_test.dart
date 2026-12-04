import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_plechovky/tg_plechovky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PlechovkyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PlechovkyState state;
  // Without the seesaw the field of the seat to move is the table box itself.
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 3,
    noSwing: true,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PlechovkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: defaultTuning.games.plechovky.tableAspect,
).table;

/// Seat A swipes from the middle of its edge straight towards the cans.
Future<void> swipeA(WidgetTester tester) async {
  final t = tableRect();
  final from = t.bottomCenter - Offset(0, t.height * 0.08);
  final f = await tester.startGesture(from);
  await f.moveTo(from - Offset(0, t.height * 0.1));
  await f.moveTo(from - Offset(0, t.height * 0.3));
  await f.up();
}

void main() {
  testWidgets('naproti: a swipe from A\'s edge throws a ball, nobody else throws', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await swipeA(tester);
    expect(st().last.by, Seat.a);
    expect(st().balls == 1 || st().scoresA.isNotEmpty, isTrue);
    await settle(tester, 40);
    expect(st().scoresB, isEmpty);
    expect(st().last.by, Seat.a);
  });

  testWidgets('naproti: a swipe away from the cans or outside the throw zone does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final t = tableRect();
    final from = t.bottomCenter - Offset(0, t.height * 0.08);
    final f = await tester.startGesture(from);
    await f.moveTo(from + const Offset(0, 40));
    await f.up();
    final g = await tester.startGesture(t.center);
    await g.moveTo(t.center - Offset(0, t.height * 0.3));
    await g.up();
    await tester.pump();
    expect(st().balls, 0);
    expect(st().last.by, isNull);
  });

  testWidgets('solo: after the person\'s turn the guide throws', (tester) async {
    final st = await start(tester, SeatMode.solo);
    for (var i = 0; i < 3; i++) {
      await swipeA(tester);
      await settle(tester, 30);
    }
    await settle(tester, 80);
    expect(st().scoresA, isNotEmpty);
    expect(st().last.by, Seat.b);
  });
}
