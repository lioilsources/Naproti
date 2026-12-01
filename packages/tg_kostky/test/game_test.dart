import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kostky/tg_kostky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KostkyV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KostkyV2State state;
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
        child: KostkyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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
  aspect: 0.72,
).table;

/// Centre of sheet row [cat] (category) in seat A's court.
Offset catOnScreen(int cat) {
  final t = tableRect();
  final share = defaultTuning.dice.trayShare;
  final sheetTop = t.height * 0.02, sheetH = t.height * (0.96 - share);
  final rowH = sheetH / 16;
  return t.topLeft + Offset(t.width / 2, sheetTop + (cat + 1.5) * rowH);
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('solo: roll, write chance, then the guide plays its whole turn', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    final roll = find.bySemanticsLabel(tr('cs', MessageKey.kostkyRoll, {'n': 3}));
    expect(roll, findsOneWidget);
    await tester.tap(roll);
    await settle(tester);
    expect(st().rolls, 1);
    expect(st().dice, hasLength(5));
    await tester.tapAt(catOnScreen(12));
    await settle(tester);
    expect(st().table(Seat.a)[12], greaterThan(0));
    expect(st().turn, Seat.b);
    await settle(tester, 80);
    expect(st().table(Seat.b).where((v) => v >= 0), hasLength(1));
    expect(st().turn, Seat.a);
  });
}
