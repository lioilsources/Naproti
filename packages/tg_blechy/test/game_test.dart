import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_blechy/tg_blechy.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.blechy;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<BlechyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BlechyState state;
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
        child: BlechyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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
    aspect: g.widthMm / g.lengthMm,
  ).table;
  final v = WorldView.fit(t.size, 0, 0, g.widthMm.toDouble(), g.lengthMm.toDouble());
  return t.topLeft + v.p(x, y);
}

/// Drags from [seat]'s start spot to the bowl's middle and lets go.
Future<void> flick(WidgetTester tester, Seat seat) async {
  final x = g.widthMm / 2, mid = g.lengthMm / 2;
  final y0 = seat == Seat.a ? g.startMm.toDouble() : (g.lengthMm - g.startMm).toDouble();
  final finger = await tester.startGesture(onField(x, y0));
  for (var k = 1; k <= 5; k++) {
    await finger.moveTo(onField(x, y0 + (mid - y0) * k / 5));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
}

int get restSteps => (g.hopMs + g.nudgeMs + g.restMs) ~/ 100 + 5;

void main() {
  testWidgets('naproti: each seat flicks from its own start spot in turn', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await flick(tester, Seat.a);
    expect([st().usedA, st().turn], [1, Seat.b]);
    // The counter hops and rests, then B's turn.
    await settle(tester, restSteps);
    await flick(tester, Seat.b);
    expect([st().usedB, st().turn], [1, Seat.a]);
    await settle(tester, restSteps);
  });

  testWidgets('naproti: a tap or a touch away from own counters does not flick', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(onField(g.widthMm / 2, g.startMm.toDouble()));
    final finger = await tester.startGesture(onField(30, 200));
    await finger.moveTo(onField(g.widthMm / 2, g.lengthMm / 2));
    await finger.up();
    await settle(tester, 3);
    expect([st().usedA, st().turn], [0, Seat.a]);
  });

  testWidgets('solo: after the person flicks, the guide flicks by itself', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await flick(tester, Seat.a);
    expect(st().turn, Seat.b);
    await settle(tester, restSteps * 2 + defaultTuning.ai.thinkMs ~/ 100 + 10);
    expect(st().usedB, greaterThanOrEqualTo(1));
  });
}
