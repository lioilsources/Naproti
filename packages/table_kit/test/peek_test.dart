import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

// specs/table.md 4.4 "Kukátko".
final TuningTablePeek peek = defaultTuning.table.peek;
const Size box = Size(300, 100);
const Key boxKey = Key('peek');

class Probe {
  final List<bool> peeks = [];
  final List<int> plays = [];
  final Set<int> faces = {};
  final Set<int> dice = {};
}

Widget host(Widget child, {bool still = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(key: boxKey, size: box, child: child),
    ),
  ),
);

Widget hand(
  Probe p, {
  Seat seat = Seat.a,
  SeatMode mode = SeatMode.naproti,
  bool turned = false,
  int count = 3,
  bool still = false,
}) => host(
  still: still,
  PeekHand(
    seat: seat,
    mode: mode,
    tuning: peek,
    count: count,
    turned: turned,
    paintFace: (c, r, i) => p.faces.add(i),
    paintBack: (c, r, i) {},
    onPlay: p.plays.add,
    onPeek: p.peeks.add,
  ),
);

/// An owner-frame point of the box → the global screen point.
Offset screen(WidgetTester tester, Offset owner, {bool turned = false}) =>
    tester.getTopLeft(find.byKey(boxKey)) + (turned ? SeatTransform(box).map(owner, Seat.b) : owner);

Duration ms(int n) => Duration(milliseconds: n);

/// A point in the owner's frame away from every card (top left), for the holding finger.
const Offset idle = Offset(4, 4);

void main() {
  testWidgets('holding reveals the faces, releasing hides them', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p));
    final g = await tester.startGesture(screen(tester, box.center(Offset.zero)));
    await tester.pump(ms(peek.holdMs ~/ 2));
    expect(p.peeks, isEmpty);
    await tester.pump(ms(peek.holdMs));
    await tester.pump(ms(peek.revealMs + 20));
    expect(p.peeks, [true]);
    expect(p.faces, {0, 1, 2});

    await g.up();
    await tester.pump(); // the hide animation starts on this frame
    await tester.pump(ms(peek.revealMs + 20));
    expect(p.peeks, [true, false]);
    p.faces.clear();
    await tester.pumpWidget(hand(p, count: 4)); // repaint: hidden again
    await tester.pump();
    expect(p.faces, isEmpty);
  });

  testWidgets('a quick tap does not reveal', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p));
    await tester.tapAt(screen(tester, box.center(Offset.zero)));
    await tester.pump(ms(peek.holdMs * 3));
    await tester.pump(ms(peek.revealMs * 3));
    expect(p.peeks, isEmpty);
    expect(p.faces, isEmpty);
  });

  testWidgets('a tap by another finger while peeking plays that card, once per hold', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p));
    final g = await tester.startGesture(screen(tester, idle));
    await tester.pump(ms(peek.holdMs + 10));
    await tester.pump(ms(peek.revealMs + 20));
    final card = PeekHandLayout(box, 3, peek).rect(1, 1).center;
    await tester.tapAt(screen(tester, card));
    await tester.pump();
    expect(p.plays, [1]);
    await tester.tapAt(screen(tester, card));
    expect(p.plays, [1]);
    await g.up();
    await tester.pump(ms(peek.revealMs + 20));
  });

  testWidgets('a tap by another finger without peeking plays nothing', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p));
    final g = await tester.startGesture(screen(tester, idle));
    await tester.tapAt(screen(tester, PeekHandLayout(box, 3, peek).rect(1, 1).center));
    await g.up();
    await tester.pump(ms(peek.holdMs * 2));
    expect(p.plays, isEmpty);
    expect(p.peeks, isEmpty);
  });

  testWidgets('dragging the held card away from the owner plays it', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p));
    final card = PeekHandLayout(box, 3, peek).rect(2, 1).center;
    final g = await tester.startGesture(screen(tester, card));
    await tester.pump(ms(peek.holdMs + 10));
    await tester.pump(ms(peek.revealMs + 20));
    await g.moveBy(Offset(0, -(peek.playDragDp + box.height)));
    await tester.pump();
    expect(p.plays, [2]);
    await g.up();
    await tester.pump(ms(peek.revealMs + 20));
  });

  testWidgets('seat B turned: touch is mirrored by SeatTransform', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p, seat: Seat.b, turned: peekTurned(Seat.b, SeatMode.naproti)));
    final g = await tester.startGesture(screen(tester, idle, turned: true));
    await tester.pump(ms(peek.holdMs + 10));
    await tester.pump(ms(peek.revealMs + 20));
    expect(p.peeks, [true]);
    final first = PeekHandLayout(box, 3, peek).rect(0, 1).center;
    final at = screen(tester, first, turned: true);
    // B's first card lies on the right of the screen and its face is upside down for A.
    expect(at.dx, greaterThan(box.width / 2));
    await tester.tapAt(at);
    expect(p.plays, [0]);
    await g.up();
    await tester.pump(ms(peek.revealMs + 20));
  });

  testWidgets("solo: the guide's hand is never peekable", (tester) async {
    expect(canPeek(Seat.b, SeatMode.solo), isFalse);
    expect(peekTurned(Seat.b, SeatMode.solo), isFalse);
    final p = Probe();
    await tester.pumpWidget(hand(p, seat: Seat.b, mode: SeatMode.solo));
    final g = await tester.startGesture(screen(tester, box.center(Offset.zero)));
    await tester.pump(ms(peek.holdMs * 4));
    await tester.tapAt(screen(tester, PeekHandLayout(box, 3, peek).rect(0, 1).center));
    await g.up();
    await tester.pump(ms(peek.revealMs * 2));
    expect(p.peeks, isEmpty);
    expect(p.faces, isEmpty);
    expect(p.plays, isEmpty);
  });

  testWidgets('loutky: each seat peeks on its own', (tester) async {
    expect(canPeek(Seat.b, SeatMode.loutky), isTrue);
    expect(peekTurned(Seat.b, SeatMode.loutky), isFalse);
    final p = Probe();
    await tester.pumpWidget(hand(p, seat: Seat.b, mode: SeatMode.loutky));
    final g = await tester.startGesture(screen(tester, idle));
    await tester.pump(ms(peek.holdMs + 10));
    expect(p.peeks, [true]);
    await g.up();
    await tester.pump(ms(peek.revealMs + 20));
  });

  testWidgets('the cup shows the dice only while held', (tester) async {
    final p = Probe();
    Widget cup() => host(
      PeekCup(
        seat: Seat.a,
        mode: SeatMode.naproti,
        tuning: peek,
        count: 2,
        paintDie: (c, r, i) => p.dice.add(i),
        onPeek: p.peeks.add,
      ),
    );
    await tester.pumpWidget(cup());
    await tester.tapAt(screen(tester, box.center(Offset.zero)));
    await tester.pump(ms(peek.holdMs * 2));
    expect(p.dice, isEmpty);
    final g = await tester.startGesture(screen(tester, box.center(Offset.zero)));
    await tester.pump(ms(peek.holdMs + 10));
    await tester.pump(ms(peek.revealMs + 20));
    expect(p.peeks, [true]);
    expect(p.dice, {0, 1});
    await g.up();
    await tester.pump(); // the hide animation starts on this frame
    await tester.pump(ms(peek.revealMs + 20));
    expect(p.peeks, [true, false]);
  });

  testWidgets('reduced motion reveals at once', (tester) async {
    final p = Probe();
    await tester.pumpWidget(hand(p, still: true));
    final g = await tester.startGesture(screen(tester, idle));
    await tester.pump(ms(peek.holdMs + 10));
    await tester.pump();
    expect(p.faces, {0, 1, 2});
    await g.up();
    await tester.pump();
  });
}
