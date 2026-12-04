import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_prase/tg_prase.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PraseV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PraseV2State state;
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
        child: PraseGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester, 30);
  return () => state;
}

/// Without the seesaw the tray sits in the middle of the table box.
Offset trayOnScreen() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: 0.8,
).table.center;

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('naproti: roll from the apron, then bank or lose the turn', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    final roll = find.bySemanticsLabel(tr('cs', MessageKey.praseRoll));
    expect(roll, findsOneWidget);
    await tester.tap(roll);
    await settle(tester);
    expect(st().die, inInclusiveRange(1, 6));
    if (st().die == 1) {
      expect([st().turn, st().turnScore], [Seat.b, 0]);
      return;
    }
    final gain = st().turnScore;
    expect(gain, st().die);
    await tester.tap(find.bySemanticsLabel(tr('cs', MessageKey.praseHold)));
    await settle(tester);
    expect(st().score(Seat.a), gain);
    expect(st().turn, Seat.b);
    expect(find.bySemanticsLabel(tr('cs', MessageKey.praseRoll)), findsOneWidget);
  });

  testWidgets('solo: tapping the tray rolls; the guide plays its turn and hands the die back', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    await tester.tapAt(trayOnScreen());
    // The state changes on the tap; the die lands after dice.roll_ms (900), before a busted turn's guide acts
    // (roll_ms + ai.think_ms), so look right after the landing.
    expect(st().die, inInclusiveRange(1, 6));
    final bust = st().turn == Seat.b;
    await settle(tester, 10);
    if (!bust) {
      expect(st().turn, Seat.a);
      await tester.tap(find.bySemanticsLabel(tr('cs', MessageKey.praseHold)));
      await tester.pump();
      expect(st().turn, Seat.b);
    }
    // The guide thinks ai.think_ms before each action and every roll tumbles dice.roll_ms; then seat A waits.
    await settle(tester, 400);
    expect(st().over, isFalse);
    expect(st().turn, Seat.a);
    expect(st().turnScore, 0);
    expect(find.bySemanticsLabel(tr('cs', MessageKey.praseRoll)), findsOneWidget);
  });
}
