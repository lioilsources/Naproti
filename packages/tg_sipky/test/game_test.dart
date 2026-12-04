import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_sipky/tg_sipky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<SipkyV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SipkyV2State state;
  // Without the seesaw the court of seat A is the table box itself.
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
        child: SipkyGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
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
  aspect: 0.72,
).table;

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A flick from the thrower's edge straight at the bull; [top] = the board is turned to the top seat.
Future<void> flick(WidgetTester tester, {bool top = false, double length = 1}) async {
  final t = tableRect();
  final g = defaultTuning.games.sipky;
  final radius = math.min(t.width * 0.42, t.height * 0.29);
  final reach = radius * g.flickReachPct / 100 * length;
  final dir = top ? 1.0 : -1.0;
  final from = top ? t.topLeft + Offset(t.width / 2, t.height * 0.1) : t.topLeft + Offset(t.width / 2, t.height * 0.9);
  final gesture = await tester.startGesture(from);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(Offset(0, dir * reach / 4));
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 16));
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
  testWidgets('naproti: A flicks three darts, the board turns, B flicks from the top', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await flick(tester, length: 0.1); // too short: no throw
    await settle(tester, 5);
    expect(st().dartsA, 0);
    await flick(tester);
    await settle(tester, 6);
    expect(st().dartsA, 1);
    await flick(tester);
    await settle(tester, 6);
    await flick(tester);
    await settle(tester, 30);
    expect(st().dartsA, 3);
    if (st().over) return;
    expect(st().turn, Seat.b);
    await flick(tester, top: true);
    await settle(tester, 6);
    expect(st().dartsB, 1);
  });

  testWidgets('solo: A throws a turn, then the guide throws its darts', (tester) async {
    final st = await start(tester, SeatMode.solo);
    for (var i = 0; i < 3; i++) {
      await flick(tester);
      await settle(tester, 6);
    }
    expect(st().dartsA, 3);
    await settle(tester, 80);
    expect(st().dartsB, greaterThan(0));
  });

  testWidgets('world pack: Farma wall and thrower; a flick still throws a dart', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(SipkyGame)), greaterThan(0));
    await flick(tester);
    await settle(tester, 6);
    expect(st().dartsA, 1);
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
