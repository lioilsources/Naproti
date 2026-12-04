import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sachy/tg_sachy.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<SachyState Function()> start(WidgetTester tester, SeatMode mode, {bool junior = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SachyState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SachyGame(setup: setup, onExit: () {}, onState: (s) => state = s, junior: junior),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of cell [sq] while the table tilts towards A (rules = physical, no flip).
Offset cellOnScreen(int sq, {int rows = 8, int cols = 8}) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    side / rows,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final view = GridBoardView(
    side,
    rows,
    cols: cols,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera),
  );
  return view.screen(view.center(sq)) + Offset(0, top);
}

void main() {
  testWidgets('naproti: a pawn moves by two taps; a tap on an empty cell selects nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(cellOnScreen(40));
    await tester.pump();
    await tester.tapAt(cellOnScreen(52));
    await tester.pump();
    await tester.tapAt(cellOnScreen(36));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[36], 'P');
    expect(st().turn, Seat.b);
  });

  testWidgets('solo: the guide answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(cellOnScreen(62));
    await tester.pump();
    await tester.tapAt(cellOnScreen(45));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().plies, 1);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plies, 2);
    expect(st().turn, Seat.a);
  });

  testWidgets('junior: the 5 × 6 board takes taps in its own cells', (tester) async {
    final st = await start(tester, SeatMode.naproti, junior: true);
    expect(st().board, 'rnbqkppppp..........PPPPPRNBQK');
    await tester.tapAt(cellOnScreen(26, rows: 6, cols: 5));
    await tester.pump();
    await tester.tapAt(cellOnScreen(17, rows: 6, cols: 5));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().board[17], 'N');
    expect(st().turn, Seat.b);
  });
}
