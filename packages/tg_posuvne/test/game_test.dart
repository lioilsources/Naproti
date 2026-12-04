import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_posuvne/tg_posuvne.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.posuvne;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PosuvneTableState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PosuvneTableState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PosuvneGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of cell [index] on the board of [seat] (no flip: rules = physical seats); B turned in naproti.
Offset cellOnScreen(Seat seat, int index, {required bool turned}) {
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.aspect,
  );
  final size = layout.table.size;
  final board = posuvneBoardRect(size, seat, turned: turned, share: g.boardShare);
  var local = posuvneCellCentre(board, g.size, index);
  if (seat == Seat.b && turned) local = SeatTransform(size).map(local, Seat.b);
  return layout.table.topLeft + local;
}

int movableCell(List<int> tiles) => tiles.indexOf(movableTiles(tiles, g.size).first);

/// The real Farma pack from the app's assets.
Future<Skin> farma(WidgetTester tester) async =>
    (await tester.runAsync(() => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma')))))!;

/// Lets the game decode its pack images (real IO) and answers how many it took from the pack.
Future<int> artLoaded(WidgetTester tester, Finder game) async {
  for (var i = 0; i < 200; i++) {
    final n = (tester.state(game) as dynamic).skinImages as int;
    if (n > 0) return n;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  return 0;
}

void main() {
  testWidgets('naproti: both slide tiles on their own boards at once', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s0 = st();
    expect(s0.tilesA, s0.tilesB);
    expect(find.text(tr('cs', MessageKey.posuvneGoal)), findsNWidgets(2));
    await tester.tapAt(cellOnScreen(Seat.a, movableCell(s0.tilesA), turned: true));
    await tester.pump();
    expect(st().movesA, 1);
    expect(st().movesB, 0);
    await tester.tapAt(cellOnScreen(Seat.b, movableCell(s0.tilesB), turned: true));
    await tester.pump();
    expect(st().movesB, 1);
    expect(st().tilesA, st().tilesB);
  });

  testWidgets('naproti: a drag toward the gap slides, a tap off the line does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s0 = st();
    final n = g.size;
    final gap = s0.tilesA.indexOf(0);
    final off = List.generate(n * n, (i) => i).firstWhere((i) => i ~/ n != gap ~/ n && i % n != gap % n);
    await tester.tapAt(cellOnScreen(Seat.a, off, turned: true));
    await tester.pump();
    expect(st().movesA, 0);
    final from = movableCell(s0.tilesA);
    final a = cellOnScreen(Seat.a, from, turned: true), b = cellOnScreen(Seat.a, gap, turned: true);
    await tester.dragFrom(a, (b - a) * 0.6);
    await tester.pump();
    expect(st().movesA, 1);
    expect(st().tilesA[from], 0);
  });

  testWidgets('solo: the guide solves its copy, the player board stays', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final s0 = st();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().movesB, greaterThan(0));
    expect(st().movesA, 0);
    expect(st().tilesA, s0.tilesA);
  });

  testWidgets('world pack: Farma table, frames and picture; a tap still slides a tile', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(PosuvneGame)), greaterThan(0));
    final s0 = st();
    await tester.tapAt(cellOnScreen(Seat.a, movableCell(s0.tilesA), turned: true));
    await tester.pump();
    expect(st().movesA, 1);
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
