import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_placacka/tg_placacka.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start, so rules = physical.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PlacackaState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PlacackaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 1);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PlacackaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// The table on screen and the card height, as the game lays them out (aspect 0.68, card 22 % of the height).
({Rect table, double ch}) geometry() {
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: 0.68,
  );
  final s = layout.table.size;
  return (table: layout.table, ch: math.min(s.height * 0.22, s.width * 0.34 * 11 / 8));
}

/// Screen point of a seat's face-down stack (rules = physical).
Offset stackOf(Seat seat) {
  final g = geometry();
  final s = g.table.size;
  final c = Offset(s.width * 0.74, s.height - g.ch * 0.5 - s.height * 0.06);
  return g.table.topLeft + (seat == Seat.a ? c : Offset(s.width - c.dx, s.height - c.dy));
}

/// Screen point in a seat's half of the shared pile.
Offset slapOf(Seat seat) {
  final g = geometry();
  return g.table.center + Offset(0, (seat == Seat.a ? 1 : -1) * g.ch * 0.35);
}

void main() {
  testWidgets('naproti: flips in turn from each stack, a slap in your half judges the pile', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await tester.tapAt(stackOf(Seat.b)); // not B's turn: ignored
    await tester.pump();
    expect(st().pile, isEmpty);
    await tester.tapAt(stackOf(Seat.a));
    await tester.pump();
    expect(st().pile.length, 1);
    expect(st().turn, Seat.b);
    await tester.tapAt(stackOf(Seat.b));
    await tester.pump();
    expect(st().pile.length, 2);
    expect(st().pileBy, [Seat.a, Seat.b]);
    final match = st().match;
    await tester.tapAt(slapOf(Seat.a));
    await tester.pump();
    expect(st().takesA, match ? 1 : 0);
    expect(st().falsesA, match ? 0 : 1);
    expect(st().falsesB + st().takesB, 0);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('naproti: both halves slap at once, the first finger counts', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(stackOf(Seat.a));
    await tester.pump();
    final b = await tester.startGesture(slapOf(Seat.b), pointer: 7);
    final a = await tester.startGesture(slapOf(Seat.a), pointer: 8);
    await tester.pump();
    // One card on the pile is never a match: both slaps are false, B's came first.
    expect(st().falsesB, 1);
    expect(st().falsesA, 1);
    await b.up();
    await a.up();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('solo: the guide flips its own cards', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(stackOf(Seat.a));
    await tester.pump();
    expect(st().turn, Seat.b);
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().flips, greaterThanOrEqualTo(2));
    // Touches in the guide's half do nothing.
    final before = st().falsesB;
    await tester.tapAt(slapOf(Seat.b));
    await tester.pump();
    expect(st().falsesB, before);
    await tester.pump(const Duration(seconds: 3));
  });
}
