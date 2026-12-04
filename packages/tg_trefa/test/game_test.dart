import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_trefa/tg_trefa.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<TrefaState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late TrefaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 3);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: TrefaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester);
  return () => state;
}

/// Lets the draw, a roll, the round pause, the swing and (in solo) the guide's answer play out.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The table as the game lays it out, tilted towards [p] (no flip: rules = physical).
({Offset topLeft, TrefaCourt court, TableProjection pr}) tableFor(Seat p) {
  final t = defaultTuning.table;
  final g = defaultTuning.games.trefa;
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: g.aspect,
  );
  final size = layout.table.size;
  final court = TrefaCourt(size, g.pool);
  final deg = TableProjection.safeDeg(
    size,
    court.die,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp * 0.75,
  );
  final pr = TableProjection(size, deg: p == Seat.a ? deg : -deg, camera: t.tilt.camera);
  return (topLeft: layout.table.topLeft, court: court, pr: pr);
}

/// Screen point of pool die [i] of physical seat [p] while the table tilts to [mover].
Offset poolDie(Seat p, int i, {Seat? mover}) {
  final t = tableFor(mover ?? p);
  return t.topLeft + t.pr.toScreen(t.court.poolAt(p, i));
}

Offset tray(Seat p) {
  final t = tableFor(p);
  return t.topLeft + t.pr.toScreen(t.court.tray(p).center);
}

Future<void> tap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump();
}

void main() {
  testWidgets('naproti: pick dice at your edge, tap the tray to roll, the round is scored', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tap(tester, tray(Seat.a)); // nothing picked: nothing happens
    expect(st().rolled(Seat.a), isFalse);
    await tap(tester, poolDie(Seat.b, 0, mover: Seat.a)); // not B's turn
    await tap(tester, poolDie(Seat.a, 0)); // d4
    await tap(tester, poolDie(Seat.a, 2)); // d8
    await tap(tester, tray(Seat.a));
    expect(st().dice[0], [4, 8]);
    expect(st().turn, Seat.b);
    await settle(tester);
    await tap(tester, poolDie(Seat.b, 5)); // d20
    await tap(tester, tray(Seat.b));
    expect(st().round, 1);
    expect(st().last.dice, [
      [4, 8],
      [20],
    ]);
    await settle(tester);
  });

  testWidgets('naproti: at most three dice, a second tap puts one back', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    for (final i in [5, 0, 1, 3]) {
      await tap(tester, poolDie(Seat.a, i));
    }
    await tap(tester, poolDie(Seat.a, 0)); // back
    await tap(tester, poolDie(Seat.a, 2));
    await tap(tester, tray(Seat.a));
    expect(st().dice[0], [6, 8, 20]);
    await settle(tester);
  });

  testWidgets('solo: the guide picks and rolls for B', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tap(tester, poolDie(Seat.a, 1));
    await tap(tester, tray(Seat.a));
    expect(st().dice[0], [6]);
    await settle(tester);
    expect(st().round, 1);
    await settle(tester);
  });
}
