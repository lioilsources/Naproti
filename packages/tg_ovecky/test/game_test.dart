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

Future<OveckyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late OveckyState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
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
}
