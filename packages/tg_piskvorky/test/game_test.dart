import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_piskvorky/tg_piskvorky.dart';

const screen = Size(400, 860);
const side = 400.0;

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PiskvorkySession> start(WidgetTester tester, SeatMode mode, {bool junior = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PiskvorkySession session;
  // Without the seesaw the board is the flat table box.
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
        child: PiskvorkyGame(setup: setup, onExit: () {}, junior: junior, onSession: (s) => session = s),
      ),
    ),
  );
  await settle(tester, 40); // the draw arrow
  return session;
}

Future<void> settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen point of a cell on the flat board (rules = physical, no flip).
Offset cellOnScreen(int cell, int n) {
  const top = (860 - side) / 2;
  final view = GridBoardView(
    side,
    n,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: 0, camera: defaultTuning.table.tilt.camera),
  );
  return view.screen(view.center(cell)) + const Offset(0, top);
}

void main() {
  testWidgets('a phone gets the smaller board; tap picks, second tap places', (tester) async {
    final g = await start(tester, SeatMode.naproti);
    final n = defaultTuning.games.piskvorky.sizePhone;
    expect(g.size, n);
    expect(g.toMove, Seat.a);
    await tester.tapAt(cellOnScreen(40, n));
    await tester.pump();
    expect(g.picked, 40);
    expect(g.history, isEmpty);
    expect(find.text(tr('cs', MessageKey.piskvorkyConfirm)), findsOneWidget);
    await tester.tapAt(cellOnScreen(41, n));
    await tester.pump();
    expect(g.picked, 41);
    await tester.tapAt(cellOnScreen(41, n));
    await settle(tester, 5);
    expect(g.state.board[41], 'a');
    expect(g.toMove, Seat.b);
    // The other person places B's stone the same way; an occupied cell is ignored.
    await tester.tapAt(cellOnScreen(41, n));
    await tester.pump();
    expect(g.picked, -1);
    await tester.tapAt(cellOnScreen(30, n));
    await tester.pump();
    await tester.tapAt(cellOnScreen(30, n));
    await settle(tester, 5);
    expect(g.state.board[30], 'b');
    expect(g.toMove, Seat.a);
  });

  testWidgets('solo: seat A places a stone, the guide answers', (tester) async {
    final g = await start(tester, SeatMode.solo);
    final n = g.size;
    final centre = (n ~/ 2) * n + n ~/ 2;
    await tester.tapAt(cellOnScreen(centre, n));
    await tester.pump();
    await tester.tapAt(cellOnScreen(centre, n));
    await settle(tester, 3);
    expect(g.history, hasLength(1));
    expect(g.toMove, Seat.b);
    await settle(tester, 20); // guide think time and the drop
    expect(g.history, hasLength(2));
    expect(g.toMove, Seat.a);
    expect('b'.allMatches(g.state.board), hasLength(1));
  });

  testWidgets('junior: 3 × 3, one tap places, three in a row ends the game', (tester) async {
    final g = await start(tester, SeatMode.naproti, junior: true);
    expect(g.size, defaultTuning.games.piskvorky.sizeJunior);
    for (final c in [0, 3, 1, 4, 2]) {
      await tester.tapAt(cellOnScreen(c, 3));
      await settle(tester, 4);
    }
    expect(g.state.over, isTrue);
    expect(g.result!.winner, Seat.a);
    expect(g.winLine, [0, 1, 2]);
  });
}
