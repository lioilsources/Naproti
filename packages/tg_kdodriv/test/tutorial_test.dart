import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_kdodriv/tg_kdodriv.dart';

const screen = Size(400, 860);
final g = defaultTuning.games.kdodriv;
final rules = KdodrivRules();
KdodrivState initial() => rules.init(kdodrivConfig(g, junior: false), 1);

Offset pickOnScreen(KdodrivState s, Seat seat, int pick) {
  final table = TableLayout.compute(
    screen,
    topInset: 0,
    bottomInset: 0,
    apronMin: defaultTuning.table.apronMinDp,
    square: false,
    aspect: g.tableAspect,
  ).table;
  return table.topLeft + KdodrivField(table.size, turnTop: false).pickCentre(seat, s, pick);
}

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/kdodriv/tutorial.yaml works on the real rules', () {
    final s0 = initial();
    expect(checkTutorial('kdodriv', tutorials['kdodriv']!, KdodrivTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the find step takes only the animal from the frame', () {
    final s0 = initial();
    final run = TutorialRun(tutorials['kdodriv']!, KdodrivTutorial(rules, s0.config), s0)
      ..next()
      ..next();
    expect(run.tryMove(const KdodrivAction.tap(Seat.a, 0)), isFalse);
    expect(run.tryMove(const KdodrivAction.tap(Seat.a, 4)), isTrue);
    expect(run.state.scoreA, 1);
  });

  test('fair play: the held-back seat taps too early until its delay passed (spec v2)', () {
    var s = rules.init({
      ...kdodrivConfig(g, junior: false),
      'waitMin': 10,
      'waitMax': 10,
      'delay': [0, 6],
    }, 1);
    s = rules.apply(s, const KdodrivAction.tick(12));
    expect(s.go, isTrue);
    expect(s.seesGo(Seat.a), isTrue);
    expect(s.seesGo(Seat.b), isFalse);
    expect(rules.view(s, Seat.b)['target'], -1);
    final early = rules.apply(s, KdodrivAction.tap(Seat.b, s.answer));
    expect(early.outcome, 'early');
    expect(early.scoreA, 1);
    s = rules.apply(s, const KdodrivAction.tick(4));
    expect(s.seesGo(Seat.b), isTrue);
    expect(rules.apply(s, KdodrivAction.tap(Seat.b, s.answer)).outcome, 'win');
  });

  testWidgets('the tutorial starts frozen, a tap plays, and it can be skipped', (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late KdodrivState state;
    final setup = TableSetup(
      tuning: defaultTuning,
      locale: 'cs',
      mode: SeatMode.solo,
      aiLevel: 2,
      tutorial: true,
      game: GameId.kdodriv,
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: screen),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: KdodrivGame(setup: setup, onExit: () {}, onState: (s) => state = s),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(tr('cs', MessageKey.kdodrivT1)), findsOneWidget);
    expect(state.tick, 0);
    expect(state.scoreA, 1); // the guide's demo tap on the woken figure
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.play));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.kdodrivT2)), findsOneWidget);
    await tester.tapAt(pickOnScreen(state, Seat.a, 0));
    await tester.pump();
    expect(state.outcome, 'win');
    await tester.tap(find.byWidgetPredicate((w) => w is GlyphButton && w.glyph == Glyph.no));
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.kdodrivT2)), findsNothing);
    expect(state.scoreA + state.scoreB, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5)); // let delayed tutorial steps run out
  });
}
