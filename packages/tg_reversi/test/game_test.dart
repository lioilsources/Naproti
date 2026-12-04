import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_reversi/tg_reversi.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<ReversiV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late ReversiV2State state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ReversiGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  // Draw arrow, then the seesaw swings to the seat to move.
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
  testWidgets('naproti: a tap on an illegal cell does nothing, a legal one places and flips', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await tester.tapAt(cellOnScreen(20)); // not legal at the start
    await tester.pump();
    expect(st().plies, 0);
    await tester.tapAt(cellOnScreen(19));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st().board[19], 'a');
    expect(st().board[27], 'a');
    expect(st().turn, Seat.b);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // the flip animation ends
    }
    expect(st().plies, 1); // nobody plays for seat B in naproti
  });

  testWidgets('solo: the guide answers after the flip', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(cellOnScreen(37));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st().plies, 1);
    // Flip animation, seesaw swing, guide think time, the guide's flip.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plies, 2);
    expect(st().turn, Seat.a);
    expect(st().discsOf(Seat.a) + st().discsOf(Seat.b), 6);
  });

  testWidgets('world pack: Farma cloth and faces load, a move still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadReversiArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(ReversiGame)) as dynamic).art as ReversiArt;
    expect(art.board, isTrue);
    expect(art.faces, hasLength(2));
    await tester.tapAt(cellOnScreen(19));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st().board[19], 'a');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
