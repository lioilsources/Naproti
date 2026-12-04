import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_machacek/tg_machacek.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<MachacekState Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late MachacekState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MachacekGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

final _layout = TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: 0.72,
);
final _table = MachacekTableLayout(_layout.table.size);

/// Screen point of [p] given in the frame of the physical seat (B is turned in naproti).
Offset onScreen(Offset p, Seat seat, {bool turned = true}) =>
    _layout.table.topLeft + _table.toFrame(p, top: seat == Seat.b, turned: turned);

Future<void> settle(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('naproti: A rolls, peeks and claims; B doubts and the cup is lifted', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().phase, MachacekPhase.roll);
    expect(find.byType(PeekCup), findsOneWidget);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.a));
    await tester.pump();
    expect(st().phase, MachacekPhase.claim);
    await settle(tester, defaultTuning.dice.rollMs + 300);
    // Holding the cup in A's apron peeks; nothing changes in the rules.
    final cup = tester.getCenter(find.byType(PeekCup));
    final g = await tester.startGesture(cup);
    await tester.pump(const Duration(milliseconds: 600));
    await g.up();
    await tester.pump();
    expect(st().phase, MachacekPhase.claim);
    await tester.tapAt(onScreen(_table.menuCell(0).center, Seat.a));
    await tester.pump();
    expect(st().claim, 31);
    expect(st().phase, MachacekPhase.answer);
    await settle(tester, 600);
    await tester.tapAt(onScreen(_table.doubtButton.center, Seat.b));
    await tester.pump();
    expect(st().outcome, isNotEmpty);
    expect(st().livesA + st().livesB, 9);
    await settle(tester, defaultTuning.games.machacek.revealMs + 300);
  });

  testWidgets('naproti: a lower claim than the current one is ignored, believing passes the cup', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.a));
    await settle(tester, defaultTuning.dice.rollMs + 300);
    await tester.tapAt(onScreen(_table.menuCell(5).center, Seat.a));
    await tester.pump();
    expect(st().claim, machacekOrder[5]);
    await settle(tester, 600);
    await tester.tapAt(onScreen(_table.believeButton.center, Seat.b));
    await tester.pump();
    expect(st().holder, Seat.b);
    await settle(tester, 600);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.b));
    await settle(tester, defaultTuning.dice.rollMs + 300);
    expect(st().phase, MachacekPhase.claim);
    await tester.tapAt(onScreen(_table.menuCell(2).center, Seat.b));
    await tester.pump();
    expect(st().phase, MachacekPhase.claim);
    await tester.tapAt(onScreen(_table.menuCell(6).center, Seat.b));
    await tester.pump();
    expect(st().claim, machacekOrder[6]);
  });

  testWidgets('solo: the guide answers the claim', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await tester.tapAt(onScreen(_table.rollButton.center, Seat.a));
    await settle(tester, defaultTuning.dice.rollMs + 300);
    await tester.tapAt(onScreen(_table.menuCell(0).center, Seat.a));
    await tester.pump();
    expect(st().turns, 2);
    await settle(tester, 3000);
    expect(st().turns, greaterThanOrEqualTo(3));
  });
}
