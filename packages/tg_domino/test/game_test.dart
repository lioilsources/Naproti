import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_domino/tg_domino.dart';

const screen = Size(400, 860);

/// First seed whose draw lets the bottom seat (A) start.
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<DominoState Function()> start(WidgetTester tester, SeatMode mode, {bool junior = false}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late DominoState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 2);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DominoGame(setup: setup, onExit: () {}, junior: junior, onState: (s) => state = s),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Seat A's hand band on screen.
Rect handBoxA() {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(screen, topInset: 0, bottomInset: 0, apronMin: t.apronMinDp);
  return dominoHandBox(layout.apronA, t);
}

/// Seat A holds the hand to peek, then a second finger taps tile [i].
Future<void> peekAndPlay(WidgetTester tester, int i) async {
  final peek = defaultTuning.table.peek;
  final box = handBoxA();
  final hold = await tester.startGesture(box.topLeft + const Offset(4, 4));
  await tester.pump(Duration(milliseconds: peek.holdMs + 20));
  await tester.pump(Duration(milliseconds: peek.revealMs + 20));
  await tester.tapAt(box.topLeft + PeekHandLayout(box.size, 7, peek).rect(i, 1).center);
  await tester.pump();
  await hold.up();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('naproti: hold to peek, a second finger plays the first tile', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().line, isEmpty);
    await peekAndPlay(tester, 0);
    expect(st().line, hasLength(1));
    expect(st().hands[Seat.a], hasLength(6));
    expect(st().turn, Seat.b);
  });

  testWidgets('naproti: a quick tap on the hand plays nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final box = handBoxA();
    await tester.tapAt(box.topLeft + PeekHandLayout(box.size, 7, defaultTuning.table.peek).rect(0, 0).center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(st().line, isEmpty);
  });

  testWidgets('solo: the guide answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    await peekAndPlay(tester, 0);
    expect(st().line, hasLength(1));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final s = st();
    expect(s.plays >= 2 || s.hands[Seat.b]!.length > 7 || s.round > 0, isTrue);
  });

  testWidgets('junior: the hand lies open, a tap plays', (tester) async {
    final st = await start(tester, SeatMode.naproti, junior: true);
    expect(st().config.open, isTrue);
    final box = handBoxA();
    await tester.tapAt(box.topLeft + OpenHand.slot(box.size, 7, 0).center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(st().line, hasLength(1));
    expect(st().turn, Seat.b);
  });
}
