import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_kvarteto/tg_kvarteto.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KvartetoState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KvartetoState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 1);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: KvartetoGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of picker [card] while seat A (bottom) is to move and the table tilts to A.
Offset pickerOnScreen(KvartetoState s, int card) {
  final t = defaultTuning.table;
  final base = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: kvartetoTableAspect,
  );
  final strip = base.table.height * defaultTuning.games.kvarteto.handShare;
  final center = Rect.fromLTRB(base.table.left, base.table.top + strip, base.table.right, base.table.bottom - strip);
  final groups = {for (final c in s.handA) quartetOf(c)}.toList()..sort();
  final layout = KvartetoLayout(center.size, groups);
  final deg = TableProjection.safeDeg(
    center.size,
    layout.card.width,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final pr = TableProjection(center.size, deg: deg, camera: t.tilt.camera);
  final r = layout.pickerCard(groups.indexOf(quartetOf(card)), memberOf(card));
  return center.topLeft + pr.toScreen(r.center);
}

void main() {
  testWidgets('naproti: a held card in the picker does nothing, a missing one is asked for', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s = st();
    expect(s.turn, Seat.a);
    await tester.tapAt(pickerOnScreen(s, s.handA.first));
    await tester.pump();
    expect(st().asks, isEmpty);
    final card = KvartetoRules().legalActions(s, Seat.a).first.card;
    await tester.tapAt(pickerOnScreen(s, card));
    await tester.pump(const Duration(milliseconds: 300));
    expect(st().asks.single.card, card);
    expect(st().asks.single.by, Seat.a);
  });

  testWidgets('solo: after a miss the guide asks by itself', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final rules = KvartetoRules();
    // Ask until the turn passes to the guide.
    for (var i = 0; i < 12 && st().turn == Seat.a && !st().over; i++) {
      final s = st();
      await tester.tapAt(pickerOnScreen(s, rules.legalActions(s, Seat.a).first.card));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final before = st().asks.length;
    expect(before, greaterThan(0));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().over || st().asks.any((k) => k.by == Seat.b) || st().asks.length > before, isTrue);
  });

  testWidgets('the hands lie face down at both table edges', (tester) async {
    await start(tester, SeatMode.naproti);
    expect(find.byType(PeekHand), findsNWidgets(2));
    expect(find.byKey(const ValueKey('kvarteto-hand-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('kvarteto-hand-b')), findsOneWidget);
  });

  testWidgets('world pack: Farma table and family pictures load, an ask still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadKvartetoArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(KvartetoGame)) as dynamic).art as KvartetoArt;
    expect(art.table, isNotNull);
    expect(art.families, hasLength(8));
    final s = st();
    final card = KvartetoRules().legalActions(s, Seat.a).first.card;
    await tester.tapAt(pickerOnScreen(s, card));
    await tester.pump(const Duration(milliseconds: 300));
    expect(st().asks.single.card, card);
  });
}
