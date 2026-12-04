import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_minigolf/tg_minigolf.dart';

const screen = Size(400, 860);

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<MinigolfV2State Function()> start(WidgetTester tester, SeatMode mode) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late MinigolfV2State state;
  // Without the seesaw the court of the seat to move is the table box itself.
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
        child: MinigolfGame(setup: setup, onExit: () {}, onState: (s) => state = s),
      ),
    ),
  );
  await settle(tester, 30);
  return () => state;
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Seat A's tee on hole 1 on screen.
Offset teeOnScreen() {
  final g = defaultTuning.games.minigolf;
  final t = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.tableAspect,
  ).table;
  final h = Hole.parse(g.h1);
  final v = WorldView.fit(t.size, 0, 0, h.w.toDouble(), h.h.toDouble(), pad: t.width * 0.05);
  return t.topLeft + v.p(h.sx, h.sy);
}

/// Seat A pulls back from its ball and lets go: a putt up the lane.
Future<void> puttA(WidgetTester tester) async {
  final tee = teeOnScreen();
  final f = await tester.startGesture(tee);
  await f.moveTo(tee + const Offset(0, 40));
  await f.moveTo(tee + const Offset(0, 110));
  await f.up();
}

void main() {
  testWidgets('naproti: pull back from the ball, the putt runs, then it is B\'s turn', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await puttA(tester);
    await settle(tester, 60);
    // Nobody else putts in naproti: A has one stroke on hole 1 and B is to move.
    expect(st().a.strokes, 1);
    expect(st().hole, 1);
    expect(st().turn, Seat.b);
    expect(find.text(tr('cs', MessageKey.minigolfHole, {'n': 1, 'par': 2, 's': 1})), findsOneWidget);
  });

  testWidgets('solo: after the person\'s putt the guide putts', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await puttA(tester);
    await settle(tester, 120);
    final s = st();
    expect(s.a.strokes > 0 || s.a.scores.isNotEmpty, isTrue);
    expect(s.b.strokes > 0 || s.b.scores.isNotEmpty || s.hole > 1, isTrue);
  });
}
