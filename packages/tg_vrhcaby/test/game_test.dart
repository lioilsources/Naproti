import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_vrhcaby/tg_vrhcaby.dart';

const screen = Size(400, 860);
const side = 400.0;
final rules = VrhcabyRules();

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<VrhcabyState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late VrhcabyState state;
  // Without the seesaw the flat table is the table box itself.
  final setup = TableSetup(
    tuning: defaultTuning,
    locale: 'cs',
    mode: mode,
    seed: seedWhereAStarts(),
    aiLevel: 2,
    noSwing: true,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: VrhcabyGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester, 40);
  return () => state;
}

/// Screen centre of point, bar or gutter [code] (rules = physical, no flip, flat table).
Offset onScreen(int code) {
  final geo = VrhcabyGeo(
    side,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: 0, camera: defaultTuning.table.tilt.camera),
  );
  return geo.area(code).center + Offset(0, (screen.height - side) / 2);
}

/// Plays one step of the seat to move by two taps (the bar needs no first tap).
Future<void> tapMove(WidgetTester tester, VrhcabyAction a) async {
  if (a.from != vrhcabyBar) {
    await tester.tapAt(onScreen(a.from));
    await tester.pump();
  }
  await tester.tapAt(onScreen(a.to));
  await settle(tester, 5);
}

/// Rolls by a tap on the table and plays the whole turn with the first legal step each time.
Future<void> playTurn(WidgetTester tester, VrhcabyState Function() st) async {
  final seat = st().turn;
  await tester.tapAt(onScreen(15));
  await settle(tester, 12);
  expect(st().rolled, hasLength(2));
  while (st().turn == seat && !st().over) {
    final before = st().dice.length;
    await tapMove(tester, rules.legalActions(st(), seat).first);
    expect(st().dice.length < before || st().turn != seat, isTrue);
  }
}

void main() {
  testWidgets('naproti: roll by a tap, move by two taps, then the other seat plays the same way', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    expect(st().dice, isEmpty);
    // A tap on an empty spot before rolling rolls the dice.
    await playTurn(tester, st);
    expect(st().turn, Seat.b);
    expect(st().turns, 1);
    await settle(tester, 5);
    await playTurn(tester, st);
    expect(st().turns, 2);
  });

  testWidgets('naproti: a tap on a checker that cannot move selects nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(onScreen(15));
    await settle(tester, 12);
    final dice = List.of(st().dice);
    await tester.tapAt(onScreen(18)); // B's checkers
    await tester.pump();
    await tester.tapAt(onScreen(10));
    await settle(tester, 5);
    expect(st().dice, dice);
  });

  testWidgets('solo: the guide rolls and plays its whole turn', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await playTurn(tester, st);
    expect(st().turn, Seat.b);
    await settle(tester, 120);
    expect(st().turn, Seat.a);
    expect(st().turns, 2);
  });
}
