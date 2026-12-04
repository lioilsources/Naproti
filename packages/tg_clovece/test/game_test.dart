import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_clovece/tg_clovece.dart';

const screen = Size(400, 860);
final rules = CloveceRules();

/// The first seed where the draw lets A start and A's first [n] rolls match [ok].
int seedWhere(bool Function(List<int> rolls) ok, int n) {
  for (var seed = 1; ; seed++) {
    if (Prng(seed).nextInt(2) != 0) continue;
    var s = rules.init(const {}, seed);
    final rolls = <int>[];
    for (var i = 0; i < n && s.turn == Seat.a && !s.moving; i++) {
      s = rules.apply(s, const CloveceAction.roll(Seat.a));
      rolls.add(s.roll);
    }
    if (rolls.length == n && ok(rolls)) return seed;
  }
}

Future<CloveceState Function()> start(WidgetTester tester, SeatMode mode, int seed) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late CloveceState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seed, aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: CloveceGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester, 40);
  return () => state;
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Screen point of grid cell [cell] while the table tilts towards A (rules = physical, no flip).
Offset cellOnScreen(int cell) {
  final t = defaultTuning.table;
  const side = 400.0;
  final top = (screen.height - side) / 2;
  final deg = TableProjection.safeDeg(
    const Size.square(side),
    side / cloveceSide,
    deg: t.tilt.deg,
    camera: t.tilt.camera,
    minDp: t.cellMinTiltedDp,
  );
  final view = GridBoardView(
    side,
    cloveceSide,
    flip: false,
    projection: TableProjection(const Size.square(side), deg: deg, camera: t.tilt.camera),
  );
  return view.screen(view.center(cell)) + Offset(0, top);
}

final rollButton = find.byKey(const ValueKey('clovece-roll'));

void main() {
  testWidgets('naproti: a six from the apron die, a tap enters the figure, then A rolls again', (tester) async {
    final st = await start(tester, SeatMode.naproti, seedWhere((r) => r.first == 6, 1));
    expect(st().turn, Seat.a);
    expect(rollButton, findsOneWidget);
    await tester.tap(rollButton);
    await settle(tester);
    expect(st().moving, isTrue);
    expect(st().roll, 6);
    await tester.tapAt(cellOnScreen(cellOf(Seat.a, 0, -1)));
    await settle(tester);
    expect(st().a.first, 0);
    expect(st().turn, Seat.a);
    expect(st().moving, isFalse);
  });

  testWidgets('solo: three tries without a six pass the turn, then the guide plays', (tester) async {
    final st = await start(tester, SeatMode.solo, seedWhere((r) => !r.contains(6), 3));
    for (var i = 0; i < 2; i++) {
      expect(rollButton, findsOneWidget);
      await tester.tap(rollButton);
      await settle(tester);
    }
    await tester.tap(rollButton);
    await tester.pump();
    expect(st().plies, 3);
    expect(st().turn, Seat.b);
    expect(rollButton, findsNothing);
    await settle(tester, 50);
    expect(st().plies, greaterThan(3));
  });
}
