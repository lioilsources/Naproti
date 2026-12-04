import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_tecky/tg_tecky.dart';

const screen = Size(400, 860);
const side = 400.0;

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<TeckyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late TeckyState state;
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
        child: TeckyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point near the middle of edge [e] (rules = physical, flat table).
Offset edgeOnScreen(int e, {Offset nudge = Offset.zero}) {
  final view = TeckyView(
    side,
    defaultTuning.games.tecky.sizePhone,
    margin: defaultTuning.games.tecky.marginBox,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: 0, camera: defaultTuning.table.tilt.camera),
  );
  return view.edgeMid(e) + nudge + const Offset(0, (860 - side) / 2);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('naproti: phone grid 4 × 4, a tap near a line draws it, closing a box keeps the turn', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().size, defaultTuning.games.tecky.sizePhone);
    // 4 × 4: box 0 has sides 0 (top), 4 (bottom), 20 (left), 21 (right).
    await tester.tapAt(edgeOnScreen(0, nudge: const Offset(6, 12))); // a generous hit area
    await settle(tester);
    expect(st().lines[0], 'a');
    expect(st().turn, Seat.b);
    for (final e in [4, 20]) {
      await tester.tapAt(edgeOnScreen(e));
      await settle(tester);
    }
    expect(st().turn, Seat.b);
    await tester.tapAt(edgeOnScreen(21));
    await settle(tester);
    expect(st().boxes[0], 'b');
    expect(st().turn, Seat.b);
    expect(find.text(tr('cs', MessageKey.teckyAgain)), findsOneWidget);
  });

  testWidgets('naproti: a tap on a drawn line does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(edgeOnScreen(0));
    await settle(tester);
    await tester.tapAt(edgeOnScreen(0));
    await settle(tester);
    expect(st().plies, 1);
  });

  testWidgets('solo: the guide answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(edgeOnScreen(0));
    await tester.pump(const Duration(milliseconds: 500));
    expect(st().plies, 1);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plies, greaterThanOrEqualTo(2));
    expect(st().turn, Seat.a);
  });
}
