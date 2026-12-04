import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_hokej/tg_hokej.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<HokejV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late HokejV2State state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: HokejGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.hokej;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.w / g.h,
  ).table;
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
  testWidgets('naproti: two fingers lead both mallets at once, each in its half', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final t = tableRect();
    final a = await tester.startGesture(t.bottomCenter - Offset(0, t.height * 0.1));
    final b = await tester.startGesture(t.topCenter + Offset(0, t.height * 0.1));
    await a.moveTo(t.bottomLeft + Offset(t.width * 0.2, -t.height * 0.2));
    await b.moveTo(t.center - Offset(0, t.height * 0.05) + Offset(t.width * 0.3, 0));
    // B's finger slides over the middle line: it stays in B's half.
    await b.moveTo(t.center + Offset(t.width * 0.3, t.height * 0.3));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final s = st();
    final h = defaultTuning.games.hokej.h;
    expect(s.a.tx, lessThan(defaultTuning.games.hokej.w ~/ 2));
    expect(s.a.ty, lessThan(h ~/ 2));
    expect(s.b.tx, greaterThan(defaultTuning.games.hokej.w ~/ 2));
    expect(s.b.ty, greaterThan(h ~/ 2));
    await a.up();
    await b.up();
  });

  testWidgets('solo: time runs; after a shot into its half the guide goes for the puck', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    final t = tableRect();
    // Seat A drives its mallet up through the puck (faceoff on A's side) to the middle line.
    final a = await tester.startGesture(t.bottomCenter - Offset(0, t.height * 0.12));
    await a.moveTo(t.center + Offset(0, t.height * 0.01));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await a.up();
    final g = defaultTuning.games.hokej;
    expect(st().tick, greaterThan(t0 + 120));
    final moved = st().b.tx != g.w ~/ 2 || st().b.ty != g.h - g.homeY || st().goalsA + st().goalsB > 0;
    expect(moved, isTrue);
  });

  testWidgets('world pack: Farma rink, puck and players; the mallet still follows the finger', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(HokejGame)), greaterThan(0));
    final t = tableRect();
    final a = await tester.startGesture(t.bottomCenter - Offset(0, t.height * 0.1));
    await a.moveTo(t.bottomLeft + Offset(t.width * 0.2, -t.height * 0.2));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(st().a.tx, lessThan(defaultTuning.games.hokej.w ~/ 2));
    await a.up();
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
