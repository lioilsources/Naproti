import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

class _Ear extends TableSound {
  final heard = <String>[];

  @override
  bool say(String key) {
    heard.add('say $key');
    return false;
  }

  @override
  void babble(String voice, int seed) => heard.add('babble $voice');

  @override
  void play(String name) {}

  @override
  Future<void> useWorld(Map<String, Uint8List> sounds) async {}

  @override
  Future<void> useBabble(String voice, List<Uint8List> syllables) async {}

  @override
  void useVoice(Set<String>? keys, LineLoader? load) {}

  @override
  void dispose() {}
}

/// The smallest game on the shell: no rules, only the frame.
class _Game extends StatefulWidget {
  const _Game(this.setup);

  final TableSetup setup;

  @override
  State<_Game> createState() => _GameState();
}

class _GameState extends State<_Game> with TickerProviderStateMixin, TableShell<_Game> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => () {};
  @override
  TableResult? get rulesResult => null;
  @override
  void newGame() => resetShell(first: false);
  @override
  void afterMove() {}

  @override
  void initState() {
    super.initState();
    initShell();
    resetShell(first: true);
  }

  @override
  void dispose() {
    disposeShell();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = TableLayout.compute(
      MediaQuery.of(context).size,
      topInset: 0,
      bottomInset: 0,
      apronMin: tableTuning.apronMinDp,
      puppets: setup.mode == SeatMode.loutky,
    );
    return shellStack(
      layout: layout,
      table: const SizedBox(),
      apron: (p) => Apron(
        turned: false,
        buttonDp: tableTuning.buttonDp,
        data: ApronData(seat: p, team: p == Seat.a ? 0 : 1, score: '0', toMove: false, guide: isGuide(p)),
      ),
      router: const SizedBox(),
    );
  }
}

Future<_GameState> _pump(WidgetTester tester, TableSetup setup) async {
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: Size(400, 800)),
      child: Directionality(textDirection: TextDirection.ltr, child: _Game(setup)),
    ),
  );
  return tester.state<_GameState>(find.byType(_Game));
}

TableSetup _setup({
  GameId? game,
  Handicap handicap = Handicap.none,
  SeatMode mode = SeatMode.naproti,
  bool comments = true,
  TableSound sound = const SilentSound(),
  void Function(Seat?)? onFinished,
  void Function()? onTutorialDone,
}) => TableSetup(
  tuning: defaultTuning,
  locale: 'cs',
  game: game,
  handicap: handicap,
  mode: mode,
  comments: comments,
  sound: sound,
  onFinished: onFinished,
  onTutorialDone: onTutorialDone,
);

const _won = [GameEvent(GameEventType.won, seat: Seat.a)];

/// Lets the draw overlay and the comment bubble finish, so no timer outlives the test.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  test('Fér hra defaults to 0 and only the difference counts', () {
    expect(_setup().handicap, Handicap.none);
    expect(Handicap.none.edge(Seat.a), 0);
    const h = Handicap(a: 3, b: 1);
    expect(h.edge(Seat.a), 2);
    expect(h.edge(Seat.b), 0);
    expect(h.withLevel(Seat.b, 3).edge(Seat.a), 0);
    expect(_setup().copyWith(seed: 5).handicap, Handicap.none);
    expect(_setup().copyWith(handicap: h).handicap, h);
  });

  test('each game follows one row of the 8.4 table', () {
    expect(handicapKindOf(GameId.dama), HandicapKind.board);
    expect(handicapKindOf(GameId.prsi), HandicapKind.cards);
    expect(handicapKindOf(GameId.postreh), HandicapKind.postreh);
    expect(handicapKindOf(GameId.kostky), HandicapKind.dice);
    expect(handicapKindOf(GameId.kulicky), HandicapKind.flick);
    expect(handicapKindOf(GameId.bowling), HandicapKind.sport);
    expect(handicapKindOf(GameId.hokej), HandicapKind.realtime);
    expect(handicapKindOf(GameId.had), HandicapKind.realtime);
    expect(handicapKindOf(GameId.krtek), HandicapKind.postreh);
    for (final g in GameId.values) {
      handicapKindOf(g); // every game has a row
    }
    final t = defaultTuning.handicap;
    for (final l in [
      t.board.fewerPieces,
      t.dice.extraRolls,
      t.realtime.paddleScale,
      t.postreh.delayMs,
      t.flick.aimScale,
      t.sport.targetScale,
      t.cards.highlightAlpha,
    ]) {
      expect(l, hasLength(t.levels + 1));
    }
  });

  testWidgets('a helped seat has unlimited hints and undoes without asking', (tester) async {
    final s = await _pump(tester, _setup(handicap: const Handicap(a: 1)));
    expect(s.hintBadge(Seat.a), isNull);
    expect(s.hintBadge(Seat.b), defaultTuning.table.hintsPerGame);
    for (var i = 0; i < 10; i++) {
      expect(s.takeHint(Seat.a, Seat.a), isTrue);
    }
    expect(s.takeHint(Seat.a, Seat.b), isFalse, reason: 'still only on its turn');
    for (var i = 0; i < defaultTuning.table.hintsPerGame; i++) {
      expect(s.takeHint(Seat.b, Seat.b), isTrue);
    }
    expect(s.takeHint(Seat.b, Seat.b), isFalse);
    expect(s.spendHint(Seat.a), isTrue);
    expect(s.hasHint(Seat.b), isFalse);
    expect(s.undoNeedsConfirm(Seat.a), isFalse);
    expect(s.undoNeedsConfirm(Seat.b), defaultTuning.table.undo.confirm);
    await _settle(tester);
  });

  testWidgets('without Fér hra nothing changes: three hints, undo asks the opponent', (tester) async {
    final s = await _pump(tester, _setup());
    expect(s.hintBadge(Seat.a), defaultTuning.table.hintsPerGame);
    expect(s.undoNeedsConfirm(Seat.a), defaultTuning.table.undo.confirm);
    await _settle(tester);
  });

  testWidgets('the shell speaks with the game\'s guide and comments an event once per gap', (tester) async {
    final ear = _Ear();
    final s = await _pump(tester, _setup(game: GameId.hokej, sound: ear));
    expect(s.guide.id, GuideId.bobr);
    s.guideSpeak(MessageKey.hintGeneric);
    expect(ear.heard.last, 'babble ${defaultTuning.guides.voices.bobr}');
    s.shellEvents(_won);
    await tester.pump();
    final said = s.guideComment!;
    expect(guidePools[GuideId.bobr]!['won'], contains(said));
    expect(find.text(tr('cs', said)), findsNWidgets(2), reason: 'face to face both edges show it');
    expect(find.byType(GuideAvatar), findsNWidgets(2));
    s.shellEvents(_won);
    expect(s.guideComment, said, reason: 'the gap holds the next line back');
    await tester.pump(Duration(milliseconds: defaultTuning.guides.showMs + 10));
    expect(s.guideComment, isNull);
    expect(find.text(tr('cs', said)), findsNothing);
    await _settle(tester);
  });

  testWidgets('no comments in a tutorial, with the setting off or without a game', (tester) async {
    var s = await _pump(tester, _setup(game: GameId.dama));
    s.tutorialActive = true;
    s.shellEvents(_won);
    expect(s.guideComment, isNull);
    s.tutorialActive = false;
    s.shellEvents(_won);
    expect(s.guideComment, isNotNull);
    await _settle(tester);

    await tester.pumpWidget(const SizedBox());
    s = await _pump(tester, _setup(game: GameId.dama, comments: false));
    s.shellEvents(_won);
    expect(s.guideComment, isNull);
    await tester.pumpWidget(const SizedBox());
    s = await _pump(tester, _setup());
    s.shellEvents(_won);
    expect(s.guideComment, isNull);
    await _settle(tester);
  });

  testWidgets('in solo the guide\'s apron shows its portrait', (tester) async {
    await _pump(tester, _setup(game: GameId.prsi, mode: SeatMode.solo));
    final avatar = tester.widget<GuideAvatar>(find.byType(GuideAvatar));
    expect(avatar.guide, GuideId.lisak);
    await _settle(tester);
  });

  testWidgets('the pause offers the rules for the seat that asks, and stays paused', (tester) async {
    Future<_GameState> paused(TableSetup setup) async {
      final g = await _pump(tester, setup);
      g.startPlay();
      g.setPaused(true);
      await tester.pump();
      return g;
    }

    final asked = <Seat>[];
    var g = await paused(TableSetup(tuning: defaultTuning, locale: 'cs', onRules: asked.add));
    await tester.tap(find.byKey(const ValueKey('pause-rules-b')));
    await tester.tap(find.byKey(const ValueKey('pause-rules-a')));
    expect(asked, [Seat.b, Seat.a]);
    expect(g.paused, isTrue);
    await tester.pumpWidget(const SizedBox());

    g = await paused(TableSetup(tuning: defaultTuning, locale: 'cs'));
    expect(find.byKey(const ValueKey('pause-rules-a')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished game is reported once with the physical winner; a resign too', (tester) async {
    final won = <Seat?>[];
    final s = await _pump(tester, _setup(onFinished: won.add));
    s.startPlay();
    expect(s.finishIfOver(false), isFalse);
    expect(won, isEmpty);
    s.resignedWinner = Seat.b;
    expect(s.finishIfOver(false), isTrue);
    expect(s.finishIfOver(true), isTrue); // still over: no second report
    expect(won, [Seat.b]);
    s.newGame();
    s.startPlay();
    s.finishIfOver(true); // rules over without a result: a draw
    expect(won, [Seat.b, null]);
    expect(s.setup.copyWith(seed: 2).onFinished, isNotNull);
    await _settle(tester);
  });

  testWidgets('only a completed tutorial earns the medal', (tester) async {
    var medals = 0;
    final s = await _pump(tester, _setup(game: GameId.dama, onTutorialDone: () => medals++));
    s.tutorialActive = true;
    s.tutorialEnded(completed: false);
    expect(s.tutorialActive, isFalse);
    expect(medals, 0);
    s.tutorialActive = true;
    s.tutorialEnded(completed: true);
    expect(medals, 1);
    await _settle(tester);
  });
}
