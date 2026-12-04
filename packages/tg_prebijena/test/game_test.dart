import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_prebijena/tg_prebijena.dart';

const screen = Size(400, 860);

/// First seed whose draw keeps rules seat A at the bottom.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PrebijenaState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PrebijenaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts());
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PrebijenaGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// A point in the physical half of [seat] on the table.
Offset half(Seat seat) {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: defaultTuning.games.prebijena.tableAspect,
  );
  final r = layout.table;
  return Offset(r.center.dx, seat == Seat.a ? r.top + r.height * 0.8 : r.top + r.height * 0.2);
}

void main() {
  testWidgets('naproti: each seat flips by tapping its half, once per round', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(half(Seat.a));
    await tester.pump();
    expect(st().flips, 1);
    expect(st().table[Seat.a], hasLength(1));
    await tester.tapAt(half(Seat.a));
    await tester.pump();
    expect(st().flips, 1);
    await tester.tapAt(half(Seat.b));
    await tester.pump();
    expect(st().flips, 2);
    expect(st().battles == 1 || st().atWar, isTrue);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });

  testWidgets('solo: the guide flips by itself after the player', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(half(Seat.a));
    await tester.pump();
    expect(st().flips, 1);
    await tester.tapAt(half(Seat.b)); // the guide's half ignores touches
    await tester.pump();
    expect(st().flips, 1);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().flips, greaterThanOrEqualTo(2));
  });

  testWidgets('world pack: Farma table and kings load, a flip still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadPrebijenaArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(PrebijenaGame)) as dynamic).art as PrebijenaArt;
    expect(art.table, isNotNull);
    expect(art.kings, hasLength(2));
    await tester.tapAt(half(Seat.a));
    await tester.pump();
    expect(st().flips, 1);
  });
}
