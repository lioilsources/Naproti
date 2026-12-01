import 'package:card_kit/card_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_pexeso/tg_pexeso.dart';

const screen = Size(400, 860);
const cols = 4, rows = 4;

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PexesoState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PexesoState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 1);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PexesoGame(setup: setup, onExit: () {}, size: (cols, rows), onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of tile [i] while the table tilts towards A (rules = physical).
Offset tileOnScreen(int i) {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: TileGrid.aspectOf(cols, rows),
  );
  final grid = TileGrid(layout.table.size, cols: cols, rows: rows);
  final deg = TableProjection.safeDeg(
    layout.table.size,
    grid.tile.width,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final pr = TableProjection(layout.table.size, deg: deg, camera: t.tilt.camera);
  return layout.table.topLeft + pr.toScreen(grid.rect(i).center);
}

void main() {
  testWidgets('naproti: a pair by two taps, a repeated tap is ignored', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s = st();
    final b = s.cards.indexWhere((c) => c == s.cards[0], 1);
    await tester.tapAt(tileOnScreen(0));
    await tester.pump();
    expect(st().open, [0]);
    await tester.tapAt(tileOnScreen(0));
    await tester.pump();
    expect(st().flips, 1);
    await tester.tapAt(tileOnScreen(b));
    await tester.pump(const Duration(milliseconds: 300));
    expect(st().pairsA, 1);
    expect(st().turn, Seat.a);
  });

  testWidgets('solo: a mismatch passes the turn and the guide flips two tiles', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final s = st();
    final other = s.cards.indexWhere((c) => c != s.cards[0]);
    await tester.tapAt(tileOnScreen(0));
    await tester.pump();
    await tester.tapAt(tileOnScreen(other));
    await tester.pump();
    expect(st().turn, Seat.b);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().flips, greaterThanOrEqualTo(4));
    expect(st().seen.length, st().flips);
  });
}
