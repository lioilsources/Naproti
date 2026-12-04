import 'dart:io';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_bowling/tg_bowling.dart';

const screen = Size(400, 860);

/// A seed whose draw lets the bottom player start ([bottom]) or the top one.
int seedWhere({required bool bottom}) {
  for (var s = 1; ; s++) {
    if ((Prng(s).nextInt(2) == 0) == bottom) return s;
  }
}

Future<BowlingV2State Function()> start(WidgetTester tester, SeatMode mode, int seed, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BowlingV2State state;
  // Without the seesaw the lane of the bottom seat is the table box itself.
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seed, aiLevel: 2, noSwing: true);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BowlingGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: defaultTuning.games.bowling.courtAspect,
).table;

/// A swipe from near [edge] of the table straight away from it.
Future<void> swipe(WidgetTester tester, {required bool bottom}) async {
  final t = tableRect();
  final dir = bottom ? -1.0 : 1.0;
  final from = bottom ? t.bottomCenter + Offset(0, -t.height * 0.06) : t.topCenter + Offset(0, t.height * 0.06);
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 6; i++) {
    await g.moveTo(from + Offset(0, dir * t.height * 0.05 * i));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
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
int worldArt(WidgetTester tester) => (tester.state(find.byType(BowlingGame)) as dynamic).worldArt as int;

void main() {
  testWidgets('world pack: only the seat to move rolls, by swiping from its own end', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, seedWhere(bottom: true), skin: skin);
    expect(worldArt(tester), greaterThan(0));
    expect(st().turn, Seat.a);
    // The top player swipes out of turn: nothing happens.
    await swipe(tester, bottom: false);
    expect(st().a.rolls, isEmpty);
    expect(st().b.rolls, isEmpty);
    await swipe(tester, bottom: true);
    expect(st().a.rolls, hasLength(1));
    expect(st().b.rolls, isEmpty);
    // While the roll plays back the table takes no touch.
    await swipe(tester, bottom: true);
    expect(st().a.rolls, hasLength(1));
    await unmount(tester);
  });

  testWidgets('naproti: only the seat to move rolls, by swiping from its own end', (tester) async {
    final st = await start(tester, SeatMode.naproti, seedWhere(bottom: true));
    expect(st().turn, Seat.a);
    // The top player swipes out of turn: nothing happens.
    await swipe(tester, bottom: false);
    expect(st().a.rolls, isEmpty);
    expect(st().b.rolls, isEmpty);
    await swipe(tester, bottom: true);
    expect(st().a.rolls, hasLength(1));
    expect(st().b.rolls, isEmpty);
    // While the roll plays back the table takes no touch.
    await swipe(tester, bottom: true);
    expect(st().a.rolls, hasLength(1));
    await unmount(tester);
  });

  testWidgets('solo: the guide starts, rolls on its own and the lane waits for the person', (tester) async {
    final st = await start(tester, SeatMode.solo, seedWhere(bottom: false));
    // The guide sits on top and was drawn to start: it is rules seat A.
    for (var i = 0; i < 400 && st().a.rolls.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(st().a.rolls, isNotEmpty);
    expect(st().b.rolls, isEmpty);
    await unmount(tester);
  });
}
