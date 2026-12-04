import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_sirky/tg_sirky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<SirkyV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SirkyV2State state;
  // Without the seesaw the flat table is the table box itself.
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 3,
    noSwing: true,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SirkyGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  await settle(tester, 30);
  return () => state;
}

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: defaultTuning.games.sirky.aspect,
).table;

/// Screen centre of match [i] in the first round (15 matches, 5 per row, 3 rows).
Offset matchOnScreen(int i) {
  final t = tableRect();
  const cols = 5, rows = 3, rowsMax = 5;
  final tallyH = t.height * 0.12;
  final area = Rect.fromLTRB(t.width * 0.06, tallyH, t.width * 0.94, t.height - tallyH);
  final cellW = area.width / cols, cellH = area.height / rowsMax;
  final r = i ~/ cols, c = i % cols;
  return t.topLeft + area.center + Offset((c - (cols - 1) / 2) * cellW, (r - (rows - 1) / 2) * cellH);
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder takeButton(int n) => find.bySemanticsLabel(tr('cs', MessageKey.sirkyTake, {'n': n}));

void main() {
  testWidgets('naproti: each seat picks matches on the table and confirms at its own edge', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    expect(st().left, 15);
    await tester.tapAt(matchOnScreen(13));
    await tester.tapAt(matchOnScreen(14));
    await tester.pump();
    // A third and a fourth tap: the fourth is refused (max 3), tapping a selected match unselects it.
    await tester.tapAt(matchOnScreen(0));
    await tester.tapAt(matchOnScreen(1));
    await tester.tapAt(matchOnScreen(0));
    await tester.pump();
    expect(takeButton(2), findsOneWidget);
    await tester.tap(takeButton(2));
    await settle(tester);
    expect(st().left, 13);
    expect(st().turn, Seat.b);

    await tester.tapAt(matchOnScreen(0));
    await tester.pump();
    await tester.tap(takeButton(1));
    await settle(tester);
    expect(st().left, 12);
    expect(st().turn, Seat.a);
  });

  testWidgets('solo: the guide answers the human take', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    await tester.tapAt(matchOnScreen(10));
    await tester.pump();
    await tester.tap(takeButton(1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st().left, 14); // the guide answers after take_ms + ai.think_ms
    await settle(tester, 40);
    expect(st().turn, Seat.a);
    expect(st().left, lessThan(14));
    expect(st().left, greaterThanOrEqualTo(11));
  });

  testWidgets('world pack: Farma table and kings load, a take still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadSirkyArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(SirkyGame)) as dynamic).art as SirkyArt;
    expect(art.table, isNotNull);
    expect(art.kings, hasLength(2));
    await tester.tapAt(matchOnScreen(14));
    await tester.pump();
    await tester.tap(takeButton(1));
    await settle(tester);
    expect(st().left, 14);
    expect(st().turn, Seat.b);
  });
}
