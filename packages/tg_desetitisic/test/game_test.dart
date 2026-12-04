import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart';

const screen = Size(400, 860);

/// A seed where rules seat A starts at the bottom and neither A's first roll nor B's first roll is a bust
/// when A keeps the first legal pick and banks.
int goodSeed() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) != 0) continue;
    final t = DesetitisicTable();
    var st = t.start(desetitisicConfig(defaultTuning.games.desetitisic), s);
    st = t.apply(st, const DesetitisicV2Action.roll(Seat.a));
    if (st.lastBust) continue;
    st = t.apply(st, t.legalActions(st, Seat.a).first);
    st = t.apply(st, const DesetitisicV2Action.bank(Seat.a));
    st = t.apply(st, const DesetitisicV2Action.roll(Seat.b));
    if (!st.lastBust) return s;
  }
}

Future<DesetitisicV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late DesetitisicV2State state;
  // Without the seesaw the court of seat A is the table box itself.
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: goodSeed(),
    aiLevel: 3,
    noSwing: true,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DesetitisicGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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

/// Centre of die [i] of an [n]-dice roll in the court of seat A, or of seat B (turned by 180°).
Offset dieOnScreen(int i, int n, {bool top = false}) {
  final t = tableRect();
  final share = defaultTuning.dice.trayShare;
  final tray = Rect.fromLTWH(t.width * 0.04, t.height * (1 - share), t.width * 0.92, t.height * (share - 0.03));
  final die = math.min(tray.width / 7.4, tray.height * 0.62);
  final p = Offset(tray.center.dx + (i - (n - 1) / 2) * die * 1.18, tray.center.dy);
  return t.topLeft + (top ? Offset(t.width - p.dx, t.height - p.dy) : p);
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final rollLabel = tr('cs', MessageKey.desetitisicRoll), bankLabel = tr('cs', MessageKey.desetitisicBank);

/// Rolls, picks the first legal selection by tapping the dice, banks; returns the banked points.
Future<int> playTurn(WidgetTester tester, DesetitisicV2State Function() st, {bool top = false}) async {
  final seat = st().turn;
  await tester.tap(find.bySemanticsLabel(rollLabel));
  await settle(tester);
  expect(st().phase, 'keep');
  final pick = DesetitisicTable().legalActions(st(), seat).first.dice;
  for (final i in pick) {
    await tester.tapAt(dieOnScreen(i, st().roll.length, top: top));
    await tester.pump();
  }
  final before = st().score(seat);
  await tester.tap(find.bySemanticsLabel(bankLabel));
  await tester.pump();
  return st().score(seat) - before;
}

void main() {
  testWidgets('solo: roll, pick, bank, then the guide plays', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    expect(await playTurn(tester, st), greaterThan(0));
    expect(st().turn, Seat.b);
    final afterA = st().toJson();
    await settle(tester, 40);
    expect(st().toJson(), isNot(afterA));
  });

  testWidgets('naproti: both people roll and bank from their own aprons', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    expect(await playTurn(tester, st), greaterThan(0));
    expect(st().turn, Seat.b);
    await settle(tester);
    expect(await playTurn(tester, st, top: true), greaterThan(0));
    expect(st().turn, Seat.a);
    expect(st().round, 2);
  });
}
