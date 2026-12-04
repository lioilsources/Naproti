import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_mlyn/tg_mlyn.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<MlynSession> start(WidgetTester tester, SeatMode mode, {bool noSwing = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late MlynSession session;
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 1,
    noSwing: noSwing,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MlynGame(setup: setup, onExit: () {}, onSession: (s) => session = s),
      ),
    ),
  );
  // Draw arrow, then the seesaw swings to the seat to move.
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return session;
}

/// Screen point of a board point; [deg] is the tilt (towards A by default, 0 without the seesaw).
Offset pointOnScreen(int point, {double? deg}) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final pr = TableProjection(const Size.square(side), deg: deg ?? t.tilt.deg, camera: t.tilt.camera);
  final view = MlynView(side, flip: false, projection: pr);
  return view.screen(view.center(point)) + Offset(0, top);
}

void main() {
  testWidgets('solo: seat A places a stone with one tap on the tilted board, the guide answers', (tester) async {
    final g = await start(tester, SeatMode.solo);
    expect(g.toMove, Seat.a);
    await tester.tapAt(pointOnScreen(22));
    await tester.pump(const Duration(milliseconds: 500)); // placement animation
    expect(g.history, hasLength(1));
    expect(g.state.board[22], 'a');
    expect(g.toMove, Seat.b);
    // Seesaw swing, guide think time, guide move animation.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(g.history, hasLength(2));
    expect(g.toMove, Seat.a);
    expect(g.state.hand(Seat.b), 8);
  });

  testWidgets('naproti: both seats place in turn, a tap on a taken point does nothing', (tester) async {
    final g = await start(tester, SeatMode.naproti, noSwing: true);
    await tester.tapAt(pointOnScreen(0, deg: 0));
    await tester.pump(const Duration(seconds: 1));
    expect(g.state.board[0], 'a');
    expect(g.toMove, Seat.b);
    await tester.tapAt(pointOnScreen(0, deg: 0)); // taken: B must pick an empty point
    await tester.pump(const Duration(seconds: 1));
    expect(g.toMove, Seat.b);
    await tester.tapAt(pointOnScreen(23, deg: 0));
    await tester.pump(const Duration(seconds: 1));
    expect(g.state.board[23], 'b');
    expect(g.lastMove, const MlynV2Action(Seat.b, -1, 23, -1));
    expect(g.toMove, Seat.a);
  });
}
