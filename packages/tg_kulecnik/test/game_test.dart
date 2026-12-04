import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kulecnik/tg_kulecnik.dart';

const screen = Size(400, 860);

/// A seed whose draw puts rules seat A at the bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KulecnikV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KulecnikV2State state;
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
        child: KulecnikGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.kulecnik;
  final r = 2 * g.ballR;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: (g.tableW + 2 * r) / (g.tableH + 2 * r),
  ).table;
}

/// A soft drag of [dy] px on the table (positive = towards the bottom edge on screen).
Future<void> drag(WidgetTester tester, Offset from, double dy) async {
  final p = await tester.startGesture(from);
  for (var i = 1; i <= 4; i++) {
    await p.moveTo(from + Offset(0, dy * i / 4));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await p.up();
}

Future<void> pumpFrames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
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
  testWidgets('naproti: A shoots away from the rack (foul), then B shoots from the top', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().shots, 0);
    final t = tableRect();
    // A drags down from the middle: the cue ball goes towards A's edge and hits nothing.
    await drag(tester, t.center + Offset(0, t.height * 0.1), 40);
    expect(st().shots, 1);
    expect(st().inner.last.foul, isTrue);
    expect(st().turn, Seat.b);
    // A touch by A now does nothing; B (top) drags towards its own edge.
    await pumpFrames(tester, 200);
    await drag(tester, t.center - Offset(0, t.height * 0.1), -40);
    expect(st().shots, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('solo: after A fouls, the guide takes its shot', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t = tableRect();
    await drag(tester, t.center + Offset(0, t.height * 0.1), 40);
    expect(st().shots, 1);
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(st().shots, greaterThanOrEqualTo(2));
    // Let any running shot finish before the test ends.
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });

  testWidgets('world pack: Farma felt, rail and pockets; a drag still shoots', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(KulecnikGame)), greaterThan(0));
    final t = tableRect();
    await drag(tester, t.center + Offset(0, t.height * 0.1), 40);
    expect(st().shots, 1);
    await pumpFrames(tester, 200);
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
