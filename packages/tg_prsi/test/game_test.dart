import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_prsi/tg_prsi.dart';

const screen = Size(400, 860);
final TuningTablePeek peek = defaultTuning.table.peek;
final TuningGamesPrsi g = defaultTuning.games.prsi;

/// A seed whose starting-seat draw keeps rules seat A at the bottom (seat A starts round 1).
int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PrsiV2State Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PrsiV2State state;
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
        child: PrsiGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  await settle(tester, 30); // the starting-seat draw
  return () => state;
}

Future<void> settle(WidgetTester tester, [int steps = 15]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Rect tableRect() => TableLayout.compute(
  screen,
  topInset: 0,
  bottomInset: 0,
  apronMin: defaultTuning.table.apronMinDp,
  square: false,
  aspect: g.aspect,
).table;

/// The draw pile on screen (no seesaw in these tests).
Offset drawPileOnScreen() {
  final t = tableRect();
  final l = PrsiLayout(t.size, handShare: g.handShare, pileShare: g.pileShare, cardAspect: peek.cardAspect);
  return t.topLeft + l.drawPile.center;
}

/// Seat A's turn: hold the hand to peek, then tap a playable card with another finger (a svršek asks for a suit);
/// without a playable card tap the draw pile.
Future<void> playA(WidgetTester tester, PrsiV2State s) async {
  final hand = sortedHand(s.hand(Seat.a));
  final plays = PrsiTable().legalActions(s, Seat.a).where((a) => a.isPlay).toList();
  if (plays.isEmpty) {
    await tester.tapAt(drawPileOnScreen());
    await tester.pump();
    return;
  }
  final plain = plays.where((a) => rankOf(a.card) != prsiQueen);
  final card = (plain.isNotEmpty ? plain.first : plays.first).card;
  final box = find.byKey(const ValueKey('prsi-hand-a'));
  final origin = tester.getTopLeft(box);
  final size = tester.getSize(box);
  final hold = await tester.startGesture(origin + const Offset(4, 4));
  await tester.pump(Duration(milliseconds: peek.holdMs + 10));
  await tester.pump(Duration(milliseconds: peek.revealMs + 20));
  final at = PeekHandLayout(size, hand.length, peek).rect(hand.indexOf(card), 1).center;
  await tester.tapAt(origin + at);
  await tester.pump();
  await hold.up();
  await tester.pump();
  if (rankOf(card) == prsiQueen) {
    await tester.tap(find.byKey(const ValueKey('prsi-suit-2')));
    await tester.pump();
  }
}

void main() {
  testWidgets('solo: seat A peeks and plays, then the guide answers', (tester) async {
    final st = await start(tester, SeatMode.solo);
    expect(st().turn, Seat.a);
    final before = st().hand(Seat.a).length; // a play takes one card away, a draw adds one or more
    await playA(tester, st());
    expect(st().turn, Seat.b);
    expect(st().hand(Seat.a).length, isNot(before));
    await settle(tester, 40);
    expect(st().turn == Seat.a || st().over, isTrue);
  });

  testWidgets('naproti: A plays from the peeked hand, B taps the draw pile', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    expect(st().turn, Seat.a);
    await playA(tester, st());
    expect(st().turn, Seat.b);
    final b = st().hand(Seat.b).length;
    await tester.tapAt(drawPileOnScreen());
    await tester.pump();
    expect(st().turn, Seat.a);
    expect(st().hand(Seat.b).length >= b, isTrue);
    await settle(tester, 5);
  });

  testWidgets('a card that does not fit is refused', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s = st();
    final hand = sortedHand(s.hand(Seat.a));
    final legal = PrsiTable().legalActions(s, Seat.a).where((a) => a.isPlay).map((a) => a.card).toSet();
    final bad = hand.where((c) => !legal.contains(c)).toList();
    if (bad.isEmpty) return; // every card fits this deal
    final box = find.byKey(const ValueKey('prsi-hand-a'));
    final origin = tester.getTopLeft(box);
    final hold = await tester.startGesture(origin + const Offset(4, 4));
    await tester.pump(Duration(milliseconds: peek.holdMs + 10));
    await tester.pump(Duration(milliseconds: peek.revealMs + 20));
    final at = PeekHandLayout(tester.getSize(box), hand.length, peek).rect(hand.indexOf(bad.first), 1).center;
    await tester.tapAt(origin + at);
    await tester.pump();
    expect(st().turn, Seat.a);
    expect(find.text(tr('cs', MessageKey.prsiNo)), findsOneWidget);
    await hold.up();
    await settle(tester, 35);
  });

  testWidgets('world pack: Farma table and figure cards load, a play still works', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadPrsiArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(PrsiGame)) as dynamic).art as PrsiArt;
    expect(art.table, isNotNull);
    expect(art.pictures, hasLength(6));
    await playA(tester, st());
    expect(st().turn, Seat.b);
  });
}
