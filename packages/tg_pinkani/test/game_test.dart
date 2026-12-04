import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pinkani/tg_pinkani.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PinkaniState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PinkaniState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PinkaniGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.pinkani;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.w / g.h,
  ).table;
}

void main() {
  testWidgets('naproti: two fingers lead both paddles at once, each in its half', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final t = tableRect();
    final g = defaultTuning.games.pinkani;
    final a = await tester.startGesture(t.bottomCenter - Offset(0, t.height * 0.1));
    final b = await tester.startGesture(t.topCenter + Offset(0, t.height * 0.1));
    // A's finger goes to the screen's left, B's to the screen's right (B's own left).
    await a.moveTo(t.bottomLeft + Offset(t.width * 0.1, -t.height * 0.1));
    await b.moveTo(t.topRight + Offset(-t.width * 0.1, t.height * 0.1));
    await tester.pump(const Duration(milliseconds: 50));
    final s = st();
    expect(s.a.tx, lessThan(g.w ~/ 2));
    expect(s.b.tx, greaterThan(g.w ~/ 2));
    await a.up();
    await b.up();
  });

  testWidgets('solo: time runs, the first serve reaches seat A', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final s = st();
    expect(s.tick, greaterThan(t0 + 200));
    // Seat A's idle paddle either returned the serve or let it through.
    expect(s.hits > 0 || s.serves > 0, isTrue);
  });
}
