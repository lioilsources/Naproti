import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_dama/tg_dama.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<DamaSession> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late DamaSession session;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 1);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DamaGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
      ),
    ),
  );
  // Draw arrow, then the seesaw swings to the seat to move.
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return session;
}

/// Screen point of a square while the table tilts towards A (rules = physical, no flip).
Offset squareOnScreen(int square) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final pr = TableProjection(const Size.square(side), deg: t.tilt.deg, camera: t.tilt.camera);
  final view = DamaView(side, flip: false, projection: pr);
  return view.screen(view.center(square)) + Offset(0, top);
}

void main() {
  testWidgets('solo: seat A moves by two taps on the tilted board, the guide answers', (tester) async {
    final g = await start(tester, SeatMode.solo);
    expect(g.toMove, Seat.a);
    await tester.tapAt(squareOnScreen(21));
    await tester.pump();
    expect(g.partial, [21]);
    await tester.tapAt(squareOnScreen(17));
    await tester.pump(const Duration(milliseconds: 500)); // move animation
    expect(g.history, hasLength(1));
    expect(g.toMove, Seat.b);
    // Seesaw swing, guide think time, guide move animation.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(g.history, hasLength(2));
    expect(g.toMove, Seat.a);
  });

  testWidgets('naproti: the table ignores the seat not on move and a tap on an empty square', (tester) async {
    final g = await start(tester, SeatMode.naproti);
    await tester.tapAt(squareOnScreen(12)); // B's piece, A to move
    await tester.pump();
    expect(g.partial, isEmpty);
    await tester.tapAt(squareOnScreen(21));
    await tester.pump();
    await tester.tapAt(squareOnScreen(16));
    await tester.pump(const Duration(seconds: 1));
    expect(g.lastMove, [21, 16]);
  });
}
