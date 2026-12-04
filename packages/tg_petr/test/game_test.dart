import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_petr/tg_petr.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PetrState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PetrState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 3);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PetrGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

({TableLayout table, PetrLayout lay}) layouts() {
  final t = defaultTuning.table;
  final g = defaultTuning.games.petr;
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: g.tableAspect,
  );
  final lay = PetrLayout(
    table.table.size,
    stripShare: g.stripShare,
    fanShare: g.fanShare,
    cardAspect: t.peek.cardAspect,
  );
  return (table: table, lay: lay);
}

/// Screen point of face-down card [i] of [n] in the middle while the table tilts towards A.
Offset fanOnScreen(int i, int n, {required bool reversed}) {
  final t = defaultTuning.table;
  final (:table, :lay) = layouts();
  final deg = TableProjection.safeDeg(
    lay.mid,
    lay.fanCardW,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final pr = TableProjection(lay.mid, deg: deg, camera: t.tilt.camera);
  return table.table.topLeft + lay.middle.topLeft + pr.toScreen(lay.fan(i, n, reversed: reversed).center);
}

void main() {
  testWidgets('naproti: A draws a card from the middle, B shuffles with the button in its turned strip', (
    tester,
  ) async {
    final st = await start(tester, SeatMode.naproti);
    final s0 = st();
    expect(s0.turn, Seat.a);
    final n = s0.handB.length;
    // B's strip is turned, so its card 0 lies rightmost and on top
    await tester.tapAt(fanOnScreen(0, n, reversed: true));
    await tester.pump();
    final s1 = st();
    expect(s1.draws, 1);
    if (!s1.over) {
      expect(s1.turn, Seat.b);
      expect(s1.handB, s0.handB.sublist(1));
      // A is the holder now; its button sits at the right end of the bottom strip
      final (:table, :lay) = layouts();
      final strip = lay.strip(Seat.a).shift(table.table.topLeft);
      if (s1.handA.length >= 2) {
        final dp = defaultTuning.table.buttonDp;
        await tester.tapAt(Offset(strip.right - Tokens.spaceSm - dp / 2, strip.center.dy));
        await tester.pump();
        expect(st().shuffledA, isTrue);
      }
      // B's shuffle button: turned strip, so at the left end of the top strip
      final top = lay.strip(Seat.b).shift(table.table.topLeft);
      final dp = defaultTuning.table.buttonDp;
      await tester.tapAt(Offset(top.left + Tokens.spaceSm + dp / 2, top.center.dy));
      await tester.pump();
      expect(st().shuffledB, st().handB.length >= 2);
    }
  });

  testWidgets('solo: after A draws, the guide draws back', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final s0 = st();
    final n = s0.handB.length;
    // Solo turns nothing: B's card n-1 lies rightmost and on top
    await tester.tapAt(fanOnScreen(n - 1, n, reversed: false));
    await tester.pump();
    expect(st().draws, 1);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().draws >= 2 || st().over, isTrue);
  });

  testWidgets('world pack: Farma portraits, Peter and table load, a draw still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadPetrArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(PetrGame)) as dynamic).art as PetrArt;
    expect(art.pictures, isNotEmpty);
    expect(art.peter, isNotNull);
    final n = st().handB.length;
    await tester.tapAt(fanOnScreen(0, n, reversed: true));
    await tester.pump();
    expect(st().draws, 1);
  });
}
