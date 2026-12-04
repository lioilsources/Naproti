import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kulicky/tg_kulicky.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.kulicky;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<KulickyV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KulickyV2State state;
  // Without the seesaw the field of seat A is the table box itself.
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
        child: KulickyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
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
  aspect: g.fieldW / g.fieldH,
).table;

/// The edge mark of [seat] on screen (rules A at the bottom).
Offset edgeOf(Seat seat) {
  final t = tableRect();
  final k = math.min(t.width / g.fieldW, t.height / g.fieldH);
  return t.center + Offset(0, (seat == Seat.a ? 1 : -1) * g.startY * k);
}

/// A drag from the seat's edge towards the hole, long enough to reach it.
Offset flickOf(Seat seat) => Offset(0, (seat == Seat.a ? -1 : 1) * g.startY / g.flickMmPerPx);

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('naproti: A flicks from the bottom, B from the top, the round is scored', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await tester.dragFrom(edgeOf(Seat.a), flickOf(Seat.a));
    await tester.pump(const Duration(milliseconds: 50));
    expect(st().turn, Seat.b);
    // Near the hole: the aim was the hole, the shot only scatters by the naproti row.
    final shot = st().shot(Seat.a);
    final s = g.scatter[g.naprotiLevel - 1];
    expect(shot.x.abs() <= s + 1 && shot.y.abs() <= s + 1, isTrue, reason: '${shot.toJson()}');
    await settle(tester);
    await tester.dragFrom(edgeOf(Seat.b), flickOf(Seat.b));
    await settle(tester);
    expect(st().round, 2);
    expect(st().turn, Seat.a);
  });

  testWidgets('a short tap is no shot', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(edgeOf(Seat.a));
    await settle(tester, 3);
    expect(st().turn, Seat.a);
    expect(st().round, 1);
  });

  testWidgets('solo: the player flicks, then the guide flicks and it is the player again', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    await tester.dragFrom(edgeOf(Seat.a), flickOf(Seat.a));
    await tester.pump(const Duration(milliseconds: 50));
    expect(st().turn, Seat.b);
    await settle(tester, 60);
    expect(st().round, 2);
    expect(st().turn, Seat.a);
  });
}
