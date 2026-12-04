import 'dart:io';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_petanque/tg_petanque.dart';

const screen = Size(400, 860);

/// A seed whose draw puts rules seat A at the bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PetanqueState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PetanqueState state;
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
        child: PetanqueGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() {
  final g = defaultTuning.games.petanque;
  return TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: (g.fieldW + 2 * g.ballR) / (g.fieldH + 2 * g.ballR),
  ).table;
}

/// A drag of [dy] px on the table (negative = up on screen).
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
int worldArt(WidgetTester tester) => (tester.state(find.byType(PetanqueGame)) as dynamic).worldArt as int;

void main() {
  testWidgets('world pack: A throws up from the bottom edge, then B throws down from the top', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(worldArt(tester), greaterThan(0));
    expect(st().throws, 0);
    expect(st().turn, Seat.a);
    final t = tableRect();
    // A drag towards A's own edge does not throw.
    await drag(tester, t.center, 120);
    expect(st().throws, 0);
    await drag(tester, t.bottomCenter - Offset(0, t.height * 0.1), -120);
    expect(st().throws, 1);
    expect(st().balls.single.by, Seat.a);
    // A holds the point, so B throws next once the ball rests.
    expect(st().turn, Seat.b);
    await pumpFrames(tester, 200);
    await drag(tester, t.topCenter + Offset(0, t.height * 0.1), 120);
    expect(st().throws, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('naproti: A throws up from the bottom edge, then B throws down from the top', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().throws, 0);
    expect(st().turn, Seat.a);
    final t = tableRect();
    // A drag towards A's own edge does not throw.
    await drag(tester, t.center, 120);
    expect(st().throws, 0);
    await drag(tester, t.bottomCenter - Offset(0, t.height * 0.1), -120);
    expect(st().throws, 1);
    expect(st().balls.single.by, Seat.a);
    // A holds the point, so B throws next once the ball rests.
    expect(st().turn, Seat.b);
    await pumpFrames(tester, 200);
    await drag(tester, t.topCenter + Offset(0, t.height * 0.1), 120);
    expect(st().throws, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('solo: after A throws, the guide throws for B', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t = tableRect();
    await drag(tester, t.bottomCenter - Offset(0, t.height * 0.1), -120);
    expect(st().throws, 1);
    await pumpFrames(tester, 400);
    expect(st().throws, greaterThanOrEqualTo(2));
    // Let any running throw finish before the test ends.
    await pumpFrames(tester, 400);
  });
}
