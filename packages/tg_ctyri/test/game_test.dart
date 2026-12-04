import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_ctyri/tg_ctyri.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<void> settle(WidgetTester tester, [int steps = 30]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<CtyriSession> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late CtyriSession session;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 1);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: CtyriGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
      ),
    ),
  );
  // Draw arrow, then the seesaw swings to the seat to move.
  await settle(tester, 40);
  return session;
}

/// Screen point in the middle of column [col]'s strip while the table tilts towards [seat] (no flip).
Offset colOnScreen(int col, Seat seat) {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(screen, topInset: 0, bottomInset: 0, apronMin: t.apronMinDp);
  final side = layout.table.width;
  final deg = TableProjection.safeDeg(
    Size.square(side),
    side / cols,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final pr = TableProjection(Size.square(side), deg: seat == Seat.a ? deg : -deg, camera: t.tilt.camera);
  final view = CtyriView(side, flip: false, projection: pr);
  return layout.table.topLeft + view.screen(view.center(2 * cols + col));
}

void main() {
  testWidgets('solo: seat A drops a disc, it slides in, the guide answers', (tester) async {
    final g = await start(tester, SeatMode.solo);
    expect(g.toMove, Seat.a);
    await tester.tapAt(colOnScreen(3, Seat.a));
    await tester.pump();
    expect(g.history, hasLength(1));
    expect(g.state.board[38], 'a');
    expect(g.toMove, Seat.b);
    // Slide, seesaw swing, guide think time, guide slide.
    await settle(tester);
    expect(g.history, hasLength(2));
    expect(g.toMove, Seat.a);
  });

  testWidgets('naproti: both seats drop by touching a column strip', (tester) async {
    final g = await start(tester, SeatMode.naproti);
    await tester.tapAt(colOnScreen(3, Seat.a));
    await tester.pump();
    expect(g.lastCell, 38);
    // The table ignores touches while the disc slides and the seesaw swings.
    await tester.tapAt(colOnScreen(5, Seat.b));
    await tester.pump();
    expect(g.history, hasLength(1));
    await settle(tester);
    expect(g.toMove, Seat.b);
    await tester.tapAt(colOnScreen(3, Seat.b));
    await tester.pump();
    expect(g.state.board[31], 'b');
    await settle(tester);
    expect(g.toMove, Seat.a);
  });
}
