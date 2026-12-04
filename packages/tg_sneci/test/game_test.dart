import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sneci/tg_sneci.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<SneciState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SneciState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SneciGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  await settle(tester);
  return () => state;
}

/// Lets the draw, a pick or a roll with its crawl, the swing and (in solo) the guide's answers play out.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const side = 400.0;
final board = SneciBoard(side, defaultTuning.games.sneci.length);

/// The projection while the table tilts towards physical seat [p] (no flip: rules = physical).
TableProjection tiltedTo(Seat p) {
  final t = defaultTuning.table;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    board.cell,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp * 0.75,
  );
  return TableProjection(const Size.square(side), deg: p == Seat.a ? deg : -deg, camera: t.tilt.camera);
}

Offset get top => Offset(0, (screen.height - side) / 2);

/// Screen point of physical seat [p]'s die while the table tilts towards [p].
Offset dieOnScreen(Seat p) => tiltedTo(p).toScreen(board.die(p)) + top;

/// Screen point in the middle of lane [i] while the table tilts towards [p].
Offset laneOnScreen(int i, Seat p) => tiltedTo(p).toScreen(board.at(i, board.length / 2)) + top;

Future<void> tapAndSettle(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump();
}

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
  testWidgets('naproti: the draft by tapping lanes, then each seat rolls its own die', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().drafting, isTrue);
    // The table belongs to the seat to move (TurnTouch): a die tap in the draft does nothing.
    await tapAndSettle(tester, dieOnScreen(Seat.a));
    expect(st().plies, 0);
    await tapAndSettle(tester, laneOnScreen(1, Seat.a));
    expect(st().owner[1], Seat.a);
    await settle(tester);
    await tapAndSettle(tester, laneOnScreen(1, Seat.b)); // taken: nothing happens
    expect(st().plies, 1);
    await tapAndSettle(tester, laneOnScreen(4, Seat.b));
    expect(st().owner[4], Seat.b);
    await settle(tester);
    await tapAndSettle(tester, laneOnScreen(0, Seat.b));
    await settle(tester);
    await tapAndSettle(tester, laneOnScreen(5, Seat.a));
    expect(st().snailsOf(Seat.a), [1, 5]);
    expect(st().snailsOf(Seat.b), [0, 4]);
    expect(st().drafting, isFalse);
    await settle(tester);
    await tapAndSettle(tester, dieOnScreen(Seat.b)); // A rolls first
    expect(st().plies, 4);
    await tapAndSettle(tester, dieOnScreen(Seat.a));
    expect(st().plies, 5);
    expect(st().last, inInclusiveRange(1, 6));
    expect(st().turn, Seat.b);
    await settle(tester);
    await tapAndSettle(tester, dieOnScreen(Seat.b));
    expect(st().plies, 6);
    await settle(tester);
  });

  testWidgets('solo: the guide picks its two snails, then rolls for B', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tapAndSettle(tester, laneOnScreen(2, Seat.a));
    expect(st().owner[2], Seat.a);
    await settle(tester);
    expect(st().plies, 3);
    expect(st().snailsOf(Seat.b).length, 2);
    final free = st().free.first;
    await tapAndSettle(tester, laneOnScreen(free, Seat.a));
    expect(st().drafting, isFalse);
    await settle(tester);
    await tapAndSettle(tester, dieOnScreen(Seat.a));
    expect(st().plies, 5);
    await settle(tester);
  });

  testWidgets('world pack: Farma ground, fields and racer snails; a lane tap still drafts', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(SneciGame)), greaterThan(0));
    expect(st().drafting, isTrue);
    await tapAndSettle(tester, laneOnScreen(1, Seat.a));
    expect(st().owner[1], Seat.a);
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
