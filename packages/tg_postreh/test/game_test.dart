import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_postreh/tg_postreh.dart';

const screen = Size(400, 860);
final rules = PostrehRules();
final g = defaultTuning.games.postreh;

int seedWhereAStarts() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) == 0) return s;
  }
}

Future<PostrehState Function()> start(WidgetTester tester, SeatMode mode, {Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late PostrehState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seedWhereAStarts(), aiLevel: 5);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PostrehGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  // Past the starting-seat draw (arrow_ms, then 500 ms).
  for (var i = 0; i < 26; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen point of [symbol] on the own card of [seat] (rules = physical seats, no flip). The card zone is the
/// apron minus its bottom row; B's apron is turned 180°.
Offset symbolOnScreen(PostrehState s, Seat seat, int symbol) {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp + screen.height * g.cardShare,
  );
  final apron = seat == Seat.a ? layout.apronA : layout.apronB;
  final zone = Size(apron.width, apron.height - t.apronMinDp);
  final radius = math.min(zone.width, zone.height) * 0.46;
  final card = s.cardOf(seat);
  final look = postrehLook(
    s.look,
    card,
    rules.symbolsOf(s, card),
    minPct: g.symbolScalePct[0],
    maxPct: g.symbolScalePct[1],
  );
  final slot = cardSlots(look.symbols.length, look.phase)[look.symbols.indexOf(symbol)];
  final local = zone.center(Offset.zero) + slot.at * radius;
  return seat == Seat.a ? apron.topLeft + local : Offset(apron.right - local.dx, apron.top + apron.height - local.dy);
}

void main() {
  testWidgets('naproti: both tap their own card at once; wrong stops, right takes', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    final s0 = st();
    expect(s0.scoreA + s0.scoreB, 0);
    final rightB = rules.answer(s0, Seat.b);
    final wrongB = rules.symbolsOf(s0, s0.cardB).firstWhere((x) => x != rightB);
    await tester.tapAt(symbolOnScreen(s0, Seat.b, wrongB));
    await tester.pump();
    expect(st().isFrozen(Seat.b), isTrue);
    expect(st().scoreB, 0);
    await tester.tapAt(symbolOnScreen(s0, Seat.a, rules.answer(s0, Seat.a)));
    await tester.pump();
    expect(st().scoreA, 1);
    expect(st().cardA, s0.middle);
    expect(find.text(tr('cs', MessageKey.postrehWait)), findsOneWidget);
  });

  testWidgets('naproti: a tap on the middle card does nothing', (tester) async {
    final st = await start(tester, SeatMode.naproti);
    await tester.tapAt(screen.center(Offset.zero));
    await tester.pump();
    expect(st().scoreA + st().scoreB, 0);
    expect(st().isFrozen(Seat.a) || st().isFrozen(Seat.b), isFalse);
  });

  testWidgets('solo: the guide takes cards after its reaction time', (tester) async {
    final st = await start(tester, SeatMode.solo);
    final t0 = st().tick;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().tick, greaterThan(t0 + 30));
    expect(st().scoreB, greaterThan(0));
    expect(st().scoreA, 0);
  });

  testWidgets('world pack: Farma table and kings load, a right tap still takes', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadPostrehArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, skin: skin);
    final art = (tester.state(find.byType(PostrehGame)) as dynamic).art as PostrehArt;
    expect(art.table, isNotNull);
    expect(art.kings, hasLength(2));
    final s0 = st();
    await tester.tapAt(symbolOnScreen(s0, Seat.a, rules.answer(s0, Seat.a)));
    await tester.pump();
    expect(st().scoreA, 1);
  });
}
