import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_krabicka/tg_krabicka.dart';

const screen = Size(400, 860);
const side = 400.0;

int seedWhere(Seat starter) {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == starter.index) return s;
  }
}

Future<KrabickaState Function()> start(WidgetTester tester, SeatMode mode, {Seat starter = Seat.a}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late KrabickaState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhere(starter), aiLevel: 3);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: KrabickaGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester);
  return () => state;
}

/// Lets the draw, a roll, flips, the swing and (in solo) the guide's answers play out.
Future<void> settle(WidgetTester tester, {int ticks = 60}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen point of a flat table point while the table leans to the bottom seat (no flip: rules = physical).
Offset onScreen(Offset board, int tiles) {
  final t = defaultTuning.table;
  final b = KrabickaBoard(side, tiles);
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    b.cellW,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp * 0.75,
  );
  final pr = TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera);
  return pr.toScreen(board) + Offset(0, (screen.height - side) / 2);
}

Offset tileOnScreen(int t, int tiles) => onScreen(KrabickaBoard(side, tiles).tile(t, Seat.a).center, tiles);

Finder chooser(MessageKey variant) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == tr('cs', MessageKey.krabickaVariant, {'variant': tr('cs', variant)}),
);

void main() {
  testWidgets('naproti: A rolls by a tap on the table, then taps tiles that make the roll', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    expect(st().plies, 0);
    await tester.tapAt(onScreen(const Offset(side / 2, side / 2), 9));
    await tester.pump();
    expect(st().plies, 1);
    expect(st().need, inInclusiveRange(2, 12));
    await settle(tester, ticks: 20);
    final need = st().need;
    final combo = KrabickaRules.combos(st().open[0], need).last;
    for (final t in tilesOf(combo)) {
      await tester.tapAt(tileOnScreen(t, 9));
      await tester.pump();
    }
    expect(st().plies, 2);
    expect(st().open[0].any(tilesOf(combo).contains), isFalse);
    expect(st().need, 0);
    await settle(tester, ticks: 20);
  });

  testWidgets('naproti: a tile outside every combination does not stick', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(onScreen(const Offset(side / 2, side / 2), 9));
    await tester.pump();
    await settle(tester, ticks: 20);
    final need = st().need;
    // A tile larger than the roll can never be part of a combination.
    if (need < 9) {
      await tester.tapAt(tileOnScreen(9, 9));
      await tester.pump();
      expect(st().plies, 1);
      expect(st().open[0], contains(9));
    }
    await settle(tester, ticks: 10);
  });

  testWidgets('naproti: the variant is chosen in the apron before the first roll', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().config.tiles, 9);
    await tester.tap(chooser(MessageKey.krabickaVariantClassic));
    await tester.pump();
    expect(st().config.tiles, 12);
    expect(st().config.dice, [12]);
    await tester.tap(chooser(MessageKey.krabickaVariantD12));
    await tester.pump();
    expect(st().config.tiles, 6);
    await tester.tapAt(onScreen(const Offset(side / 2, side / 2), 6));
    await tester.pump();
    expect(st().dice.single, inInclusiveRange(1, 6));
    expect(chooser(MessageKey.krabickaVariantJunior), findsNothing);
    await settle(tester, ticks: 20);
  });

  testWidgets('solo: the guide plays its turn when it starts', (tester) async {
    final st = await start(tester, SeatMode.solo, starter: Seat.b);
    await settle(tester, ticks: 80);
    expect(st().plies, greaterThan(0));
  });
}
