import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_cara/tg_cara.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.cara;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<CaraV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late CaraV2State state;
  // Without the seesaw the field is the flat table box.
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
        child: CaraGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  await settle(tester, 30);
  return () => state;
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen point of world mm (x, y); world y = 0 is seat A's (bottom) edge.
Offset onField(double x, double y) {
  final t = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.widthMm / (2 * g.halfMm),
  ).table;
  final v = WorldView.fit(t.size, 0, 0, g.widthMm.toDouble(), 2.0 * g.halfMm);
  return t.topLeft + v.p(x, y);
}

/// Drags from [seat]'s edge to an aim [y] mm from the line (negative short of it) and lets go.
Future<void> throwCoin(WidgetTester tester, Seat seat, int y) async {
  final h = g.halfMm.toDouble(), x = g.widthMm / 2;
  double world(num d) => seat == Seat.a ? h + d : h - d;
  final finger = await tester.startGesture(onField(x, world(-h + 15)));
  for (var k = 1; k <= 5; k++) {
    await finger.moveTo(onField(x, world(-h + 15 + (h - 15 + y) * k / 5)));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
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
  testWidgets('naproti: each seat throws from its own edge; the round ends after B', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await throwCoin(tester, Seat.a, -40);
    expect(st().turn, Seat.b);
    final a = st().coinOf(Seat.a).y;
    expect(a, inInclusiveRange(-40 - g.seatScatter - 1, -40 + g.seatScatter + 1));
    // The coin slides to rest, then B's turn.
    await settle(tester, (g.throwMs + g.restMs) ~/ 100 + 5);
    await throwCoin(tester, Seat.b, -30);
    final s = st();
    expect([s.round, s.turn], [2, Seat.a]);
    expect(s.coinOf(Seat.b).y, inInclusiveRange(-30 - g.seatScatter - 1, -30 + g.seatScatter + 1));
    await settle(tester, (g.throwMs + g.restMs) ~/ 100 + 5);
  });

  testWidgets('naproti: a tap or a touch beyond the line does not throw', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(onField(g.widthMm / 2, 20));
    await tester.tapAt(onField(g.widthMm / 2, g.halfMm * 1.5));
    await settle(tester, 3);
    expect([st().turn, st().round], [Seat.a, 1]);
  });

  testWidgets('solo: after the person throws, the guide throws by itself', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await throwCoin(tester, Seat.a, -25);
    expect(st().turn, Seat.b);
    await settle(tester, (g.throwMs * 2 + g.restMs * 2 + defaultTuning.ai.thinkMs) ~/ 100 + 10);
    expect(st().round, greaterThanOrEqualTo(2));
  });

  testWidgets('world pack: Farma field, rim, line and throwers; a throw still lands', (tester) async {
    final skin = await farma(tester);
    final st = await start(tester, SeatMode.naproti, skin: skin);
    expect(await artLoaded(tester, find.byType(CaraGame)), greaterThan(0));
    expect(st().turn, Seat.a);
    await throwCoin(tester, Seat.a, -40);
    expect(st().turn, Seat.b);
    await settle(tester, (g.throwMs + g.restMs) ~/ 100 + 5);
    await tester.pumpWidget(const SizedBox());
    skin.dispose();
  });
}
