import 'dart:io';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_soupana/tg_soupana.dart';

const screen = Size(400, 860);

/// A seed whose draw puts rules seat A at the bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<SoupanaState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SoupanaState state;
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
        child: SoupanaGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.soupana;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.fieldW / g.fieldH,
  ).table;
}

/// A drag of [dy] px on the table (negative = towards the top edge on screen).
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

/// The Farma pack from the repo with its art decoded up front (real I/O), so the game's own loads answer from the
/// skin's cache inside the test's fake time.
Future<Skin> farma(WidgetTester tester) async => (await tester.runAsync(() async {
  final skin = await Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma')));
  for (final slot in skin.pack.slots.keys) {
    if (slot.startsWith('board.') || slot.startsWith('props.')) await skin.image(slot);
  }
  for (final team in [0, 1]) {
    for (final role in Role.values) {
      await skin.figure(team, role);
    }
  }
  return skin;
}))!;

/// World images the game draws (its @visibleForTesting `worldArt`).
int worldArt(WidgetTester tester) => (tester.state(find.byType(SoupanaGame)) as dynamic).worldArt as int;

void main() {
  testWidgets('world pack: A slides up from the bottom, then B slides down from the top', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(worldArt(tester), greaterThan(0));
    expect(st().thrown, 0);
    final t = tableRect();
    // A drags up: the stone goes from A's edge towards the target.
    await drag(tester, t.center + Offset(0, t.height * 0.3), -t.height * 0.25);
    expect(st().thrown, 1);
    expect(st().turn, Seat.b);
    // A backwards drag by B does not throw; a forward one (down) does.
    await pumpFrames(tester, 200);
    await drag(tester, t.center - Offset(0, t.height * 0.3), -40);
    expect(st().thrown, 1);
    await drag(tester, t.center - Offset(0, t.height * 0.3), t.height * 0.25);
    expect(st().thrown, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('naproti: A slides up from the bottom, then B slides down from the top', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().thrown, 0);
    final t = tableRect();
    // A drags up: the stone goes from A's edge towards the target.
    await drag(tester, t.center + Offset(0, t.height * 0.3), -t.height * 0.25);
    expect(st().thrown, 1);
    expect(st().turn, Seat.b);
    // A backwards drag by B does not throw; a forward one (down) does.
    await pumpFrames(tester, 200);
    await drag(tester, t.center - Offset(0, t.height * 0.3), -40);
    expect(st().thrown, 1);
    await drag(tester, t.center - Offset(0, t.height * 0.3), t.height * 0.25);
    expect(st().thrown, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('solo: after A throws, the guide throws', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t = tableRect();
    await drag(tester, t.center + Offset(0, t.height * 0.3), -t.height * 0.25);
    expect(st().thrown, 1);
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(st().thrown + 8 * st().ends.length, greaterThanOrEqualTo(2));
    // Let any running throw finish before the test ends.
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}
