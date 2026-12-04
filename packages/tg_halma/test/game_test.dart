import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_halma/tg_halma.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<HalmaState Function()> start(WidgetTester tester, SeatMode mode, {bool junior = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late HalmaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: HalmaGame(setup: setup, onExit: () {}, onState: (s) => state = s, junior: junior),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of cell [sq] on an [n] × [n] board while the table tilts towards A (no flip).
Offset cellOnScreen(int sq, {int n = 8}) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    side / n,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final view = GridBoardView(
    side,
    n,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera),
  );
  return view.screen(view.center(sq)) + Offset(0, top);
}

Future<void> tapCell(WidgetTester tester, int sq, {int n = 8}) async {
  await tester.tapAt(cellOnScreen(sq, n: n));
  await tester.pump();
}

void main() {
  testWidgets('naproti: a piece steps by two taps; a tap on an empty cell selects nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tapCell(tester, 27);
    await tapCell(tester, 24);
    expect(st().plies, 0);
    await tapCell(tester, 32);
    await tapCell(tester, 24);
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[24], 'a');
    expect(st().turn, Seat.b);
  });

  testWidgets('solo: the guide answers, then a tap on the final square plays the jump chain', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tapCell(tester, 32);
    await tapCell(tester, 24);
    expect(st().plies, 1);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plies, 2);
    expect(st().turn, Seat.a);
    await tapCell(tester, 50);
    await tapCell(tester, 16);
    expect(st().board[16], 'a');
    expect(st().board[50], '.');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });

  testWidgets('junior: 6 × 6 with six pieces each', (tester) async {
    final st = await start(tester, SeatMode.naproti, junior: true);
    expect(st().piecesOf(Seat.a), hasLength(6));
    await tapCell(tester, 31, n: 6);
    await tapCell(tester, 26, n: 6);
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[26], 'a');
  });
}
