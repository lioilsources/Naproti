import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_zebriky/tg_zebriky.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<ZebrikyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late ZebrikyState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ZebrikyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester);
  return () => state;
}

/// Lets the draw, a roll with its walk, the swing and (in solo) the guide's answer play out.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen point of physical seat [p]'s die while the table tilts towards [p] (no flip: rules = physical).
Offset dieOnScreen(Seat p) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final board = ZebrikyBoard(side, turns: defaultTuning.games.zebriky.turns);
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    board.fieldR * 2,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp * 0.75,
  );
  final pr = TableProjection(const Size.square(side), deg: p == Seat.a ? deg : -deg, camera: t.tilt.camera);
  return pr.toScreen(board.die(p)) + Offset(0, top);
}

/// The die chooser in the apron showing [die].
Finder chooser(String die) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == tr('cs', MessageKey.zebrikyDie, {'die': die}),
);

void main() {
  testWidgets('naproti: each seat rolls by tapping its own die', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(dieOnScreen(Seat.b)); // not B's turn: nothing happens
    await tester.pump();
    expect(st().plies, 0);
    await tester.tapAt(dieOnScreen(Seat.a));
    await tester.pump();
    expect(st().plies, 1);
    expect(st().pos[0], inInclusiveRange(1, 50));
    expect(st().turn, Seat.b);
    await settle(tester);
    await tester.tapAt(dieOnScreen(Seat.b));
    await tester.pump();
    expect(st().plies, 2);
    await settle(tester);
  });

  testWidgets('naproti: the die is chosen in the apron before the first roll', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().config.faces, 6);
    await tester.tap(chooser('d6'));
    await tester.pump();
    expect(st().config.faces, 8);
    await tester.tap(chooser('d8'));
    await tester.pump();
    expect(st().config.faces, 4);
    await tester.tapAt(dieOnScreen(Seat.a));
    await tester.pump();
    expect(st().last, inInclusiveRange(1, 4));
    expect(chooser('d4'), findsNothing);
    await settle(tester);
  });

  testWidgets('solo: the guide rolls for B', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(dieOnScreen(Seat.a));
    await tester.pump();
    expect(st().plies, 1);
    await settle(tester);
    expect(st().plies, 2);
    expect(st().turn, Seat.a);
  });
}
