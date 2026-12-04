import 'dart:io';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_pinkani/tg_pinkani.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PinkaniState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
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
        child: PinkaniGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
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
int worldArt(WidgetTester tester) => (tester.state(find.byType(PinkaniGame)) as dynamic).worldArt as int;

void main() {
  testWidgets('world pack: two fingers lead both paddles at once, each in its half', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(worldArt(tester), greaterThan(0));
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
