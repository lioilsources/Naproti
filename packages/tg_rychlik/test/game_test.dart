import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart' show repoRoot;
import 'package:table_kit/table_kit.dart';
import 'package:tg_rychlik/tg_rychlik.dart';

const screen = Size(400, 860);
final rules = RychlikRules();
final _g = defaultTuning.games.rychlik;

/// The deal the game makes for [seed] (same config as the game builds from tuning).
RychlikState deal(int seed) =>
    rules.init({'ranks': _g.ranks, 'colors': _g.colors, 'hand': _g.hand, 'row': _g.row, 'wrap': _g.wrap}, seed);

/// The only pile the card at [slot] fits, or -1 when it fits none or both.
int singlePile(RychlikState s, Seat seat, int slot) {
  final c = s.rowOf(seat)[slot];
  final fit = [
    for (var p = 0; p < 2; p++)
      if (c >= 0 && s.config.fits(c, s.top(p))) p,
  ];
  return fit.length == 1 ? fit.single : -1;
}

/// First slot of [seat] with exactly one fitting pile: (slot, pile), or null.
(int, int)? single(RychlikState s, Seat seat) {
  for (var i = 0; i < s.rowOf(seat).length; i++) {
    final p = singlePile(s, seat, i);
    if (p >= 0) return (i, p);
  }
  return null;
}

/// First seed where the bottom seat (A) starts and both seats have a single-fit card on different piles.
int goodSeed() {
  for (var s = 1; ; s++) {
    if (Prng(s).nextInt(2) != 0) continue;
    final st = deal(s);
    final a = single(st, Seat.a), b = single(st, Seat.b);
    if (a != null && b != null && a.$2 != b.$2) return s;
  }
}

Future<RychlikState Function()> start(WidgetTester tester, SeatMode mode, int seed, {int level = 1, Skin? skin}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late RychlikState state;
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', mode: mode, seed: seed, aiLevel: level);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RychlikGame(setup: setup, onExit: () {}, onState: (s) => state = s, skin: skin),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return () => state;
}

/// Screen positions while rules = physical seats (A at the bottom).
({Offset Function(Seat, int) slot, Offset Function(int, Seat) pile}) places() {
  final t = defaultTuning.table;
  final layout = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: t.apronMinDp,
    square: false,
    aspect: RychlikTable.aspect,
  );
  final v = RychlikTable(layout.table.size, places: _g.row);
  final o = layout.table.topLeft;
  return (
    slot: (seat, i) => o + v.slot(seat, i).center,
    // Each seat reaches the pile from its own side of the middle line.
    pile: (p, seat) => o + v.pile(p).center + Offset(0, (seat == Seat.a ? 0.3 : -0.3) * v.pile(p).height),
  );
}

void main() {
  testWidgets('naproti: both seats tap a card at once, each goes to its only fitting pile', (tester) async {
    final seed = goodSeed();
    final st = await start(tester, SeatMode.naproti, seed);
    final s = st();
    final (ia, pa) = single(s, Seat.a)!;
    final (ib, pb) = single(s, Seat.b)!;
    final pos = places();
    final ga = await tester.startGesture(pos.slot(Seat.a, ia), pointer: 1);
    final gb = await tester.startGesture(pos.slot(Seat.b, ib), pointer: 2);
    await ga.up();
    await gb.up();
    await tester.pump();
    expect(st().plays, [1, 1]);
    expect(st().top(pa), s.rowOf(Seat.a)[ia]);
    expect(st().top(pb), s.rowOf(Seat.b)[ib]);
  });

  testWidgets('naproti: drag a card onto a pile; a card that fits nowhere stays', (tester) async {
    final seed = goodSeed();
    final st = await start(tester, SeatMode.naproti, seed);
    final s = st();
    final legal = rules.legalActions(s, Seat.a).first;
    final pos = places();
    final g = await tester.startGesture(pos.slot(Seat.a, legal.slot), pointer: 3);
    await g.moveTo(pos.slot(Seat.a, legal.slot) + const Offset(0, -40));
    await g.moveTo(pos.pile(legal.pile, Seat.a));
    await g.up();
    await tester.pump();
    expect(st().plays[0], 1);
    expect(st().top(legal.pile), s.rowOf(Seat.a)[legal.slot]);
    final now = st();
    final stuck = [
      for (var i = 0; i < now.rowOf(Seat.a).length; i++)
        if (now.rowOf(Seat.a)[i] >= 0 && !rules.legalActions(now, Seat.a).any((a) => a.slot == i)) i,
    ];
    if (stuck.isNotEmpty) {
      await tester.tapAt(pos.slot(Seat.a, stuck.first));
      await tester.pump();
      expect(st().plays[0], 1);
    }
  });

  testWidgets('solo: the guide plays on its own', (tester) async {
    final st = await start(tester, SeatMode.solo, goodSeed(), level: 5);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(st().plays[1], greaterThanOrEqualTo(1));
  });

  testWidgets('world pack: Farma table and kings load, a tap still plays', (tester) async {
    final skin = (await tester.runAsync(
      () => Skin.open('farma', FilePackSource(Directory('$repoRoot/app/assets/packs/farma'))),
    ))!;
    // Decode once outside the fake clock; the game then reads the skin's cache.
    final warm = (await tester.runAsync(() => loadRychlikArt(skin)))!;
    expect(warm.count, greaterThan(0));
    final st = await start(tester, SeatMode.naproti, goodSeed(), skin: skin);
    final art = (tester.state(find.byType(RychlikGame)) as dynamic).art as RychlikArt;
    expect(art.table, isNotNull);
    expect(art.kings, hasLength(2));
    final s = st();
    final (ia, pa) = single(s, Seat.a)!;
    await tester.tapAt(places().slot(Seat.a, ia));
    await tester.pump();
    expect(st().plays[0], 1);
    expect(st().top(pa), s.rowOf(Seat.a)[ia]);
  });
}
