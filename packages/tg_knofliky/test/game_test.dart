import 'dart:io';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_knofliky/tg_knofliky.dart';

const screen = Size(400, 860);

/// A seed whose draw puts rules seat A at the bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KnoflikyState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KnoflikyState state;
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
        child: KnoflikyGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

final g = defaultTuning.games.knofliky;

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: (g.w + 2 * g.ballR) / (g.h + 2 * (g.goalDepth + g.ballR)),
).table;

/// Screen position of a pitch point (flat table, rules A at the bottom).
Offset onScreen(P p) {
  final t = tableRect();
  final r = g.ballR.toDouble(), d = g.goalDepth.toDouble();
  final view = WorldView.fit(t.size, -r, -d - r, g.w + r, g.h + d + r);
  return t.topLeft + view.p(p.x, p.y);
}

/// A pull of [dy] px from [from] (positive = towards the bottom edge on screen).
Future<void> pull(WidgetTester tester, Offset from, double dy) async {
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
int worldArt(WidgetTester tester) => (tester.state(find.byType(KnoflikyGame)) as dynamic).worldArt as int;

void main() {
  testWidgets('world pack: A pulls its button back and flicks, then B flicks from the top', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(worldArt(tester), greaterThan(0));
    expect(st().flicks, 0);
    // B's button cannot be pulled while A is to move.
    await pull(tester, onScreen(st().bodies[4]), -60);
    expect(st().flicks, 0);
    // A pulls its left button down: it flicks up the pitch.
    final before = st().bodies[1];
    await pull(tester, onScreen(before), 60);
    expect(st().flicks, 1);
    expect(st().bodies[1].y, greaterThan(before.y));
    expect(st().turn, Seat.b);
    await pumpFrames(tester, 200);
    // B pulls its button up (towards its own edge): it flicks towards A.
    await pull(tester, onScreen(st().bodies[4]), -60);
    expect(st().flicks, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('naproti: A pulls its button back and flicks, then B flicks from the top', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().flicks, 0);
    // B's button cannot be pulled while A is to move.
    await pull(tester, onScreen(st().bodies[4]), -60);
    expect(st().flicks, 0);
    // A pulls its left button down: it flicks up the pitch.
    final before = st().bodies[1];
    await pull(tester, onScreen(before), 60);
    expect(st().flicks, 1);
    expect(st().bodies[1].y, greaterThan(before.y));
    expect(st().turn, Seat.b);
    await pumpFrames(tester, 200);
    // B pulls its button up (towards its own edge): it flicks towards A.
    await pull(tester, onScreen(st().bodies[4]), -60);
    expect(st().flicks, 2);
    await pumpFrames(tester, 200);
  });

  testWidgets('solo: after A flicks, the guide takes its flick', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await pull(tester, onScreen(st().bodies[2]), 60);
    expect(st().flicks, 1);
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(st().flicks, greaterThanOrEqualTo(2));
    // Let any running flick finish before the test ends.
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}
