import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_rybky/tg_rybky.dart';

const screen = Size(400, 860);
final rules = RybkyRules();
final g = defaultTuning.games.rybky;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<RybkyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late RybkyState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RybkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of the pond point ([x], [y]) (rules seat A at the bottom, no flip).
Offset onScreen(int x, int y) {
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.width / g.height,
  ).table;
  return table.topLeft + PondView(table.size, width: g.width, height: g.height, flip: false).toScreen(x, y);
}

/// Pumps short frames until both seats have a fish in their half.
Future<void> waitForFish(WidgetTester tester, RybkyState Function() st) async {
  for (var i = 0; i < 100 && (rules.targets(st(), Seat.a).isEmpty || rules.targets(st(), Seat.b).isEmpty); i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  test('the tuning gives the rules their default config', () {
    expect(RybkyConfig.fromJson(rybkyConfig(g)).toJson(), const RybkyConfig().toJson());
  });

  testWidgets('naproti: both catch a fish in their own half at once', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(find.text(tr('cs', MessageKey.rybkyCatch)), findsNWidgets(2));
    await waitForFish(tester, st);
    final s = st();
    final fa = rules.targets(s, Seat.a).first, fb = rules.targets(s, Seat.b).first;
    final a = await tester.startGesture(onScreen(fa.x, fa.y));
    final b = await tester.startGesture(onScreen(fb.x, fb.y));
    await a.up();
    await b.up();
    await tester.pump();
    expect(st().caughtA, 1);
    expect(st().caughtB, 1);
    expect(st().scoreA, g.points[fa.size]);
    expect(st().scoreB, g.points[fb.size]);
  });

  testWidgets('naproti: a cast into empty water catches nothing and the line is out', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s = st();
    final c = s.config;
    ({int x, int y})? spot;
    for (var y = c.height - 20; y > c.half && spot == null; y -= 60) {
      for (var x = 20; x < c.width && spot == null; x += 60) {
        if (rules.hooked(s, Seat.a, x, y) == null) spot = (x: x, y: y);
      }
    }
    await tester.tapAt(onScreen(spot!.x, spot.y));
    await tester.pump();
    expect(st().caughtA + st().caughtB, 0);
    expect(rules.canCast(st(), Seat.a), isFalse);
  });

  testWidgets('solo: time runs and the guide catches fish in its half', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().tick, greaterThan(t0 + 60));
    expect(st().caughtB, greaterThan(0));
    expect(st().caughtA, 0);
  });
}
