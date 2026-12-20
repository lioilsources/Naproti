import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:naproti/src/home/avatar.dart';
import 'package:naproti/src/home/home.dart';
import 'package:naproti/src/home/parental_gate.dart';
import 'package:naproti/src/launcher.dart';
import 'package:naproti/src/rules.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart' show Seat;
import 'package:table_kit/table_kit.dart' show GlyphButton, SeatMode, TableSetup;
import 'package:tg_dama/tg_dama.dart';

void main() {
  late Directory dir;
  late MetaStore meta;
  late GameLauncher launcher;
  AvatarArt? avatars;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_test');
    meta = await MetaStore.open(dir);
    launcher = GameLauncher(tuning: defaultTuning, openStore: false);
  });
  tearDown(() async {
    launcher.dispose();
    await dir.delete(recursive: true);
  });

  Future<void> pumpHome(WidgetTester tester, {VoidCallback? onGallery}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => avatars ??= await AvatarArt.load());
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(s, b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        home: HomeScreen(
          tuning: defaultTuning,
          locale: 'cs',
          meta: meta,
          launcher: launcher,
          avatars: avatars,
          onGallery: onGallery,
          random: math.Random(1),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  /// Lets real async work (file writes, asset decoding) finish, then rebuilds.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Drops the table so no game timer outlives the test.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('a child makes a profile without typing and it survives a restart', (tester) async {
    await pumpHome(tester);
    expect(avatars!.ids, hasLength(14), reason: 'Farma cast as avatars');
    await tap(tester, 'add');
    await tap(tester, 'avatar-kohout');
    await tap(tester, 'color-2');
    await tester.tap(find.byKey(const ValueKey('save')));
    await settle(tester);
    expect(meta.state.profiles, [const Profile(id: 1, avatar: 'kohout', color: 2)]);
    expect(find.byKey(const ValueKey('profile-1')), findsOneWidget);
    final again = await tester.runAsync(() => MetaStore.open(dir));
    expect(again!.state.profiles, meta.state.profiles);
  });

  testWidgets('profile against the guide: category, game, world, then the table', (tester) async {
    await tester.runAsync(() => meta.update((s) => s.addProfile('ovecka', 0)));
    await pumpHome(tester);
    await tap(tester, 'next');
    expect(find.byKey(const ValueKey('engine-board')), findsNothing, reason: 'nobody seated yet');
    expect(find.byKey(const ValueKey('guide')), findsNothing, reason: 'the guide only takes seat B');
    await tap(tester, 'profile-1');
    await tap(tester, 'guide');
    await tap(tester, 'next');
    await tap(tester, 'engine-board');
    await tap(tester, 'game-dama');
    expect(find.byKey(const ValueKey('world-farma')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('world-dzungle')));
    await settle(tester);
    expect(find.byType(DamaGame), findsOneWidget);
    final game = tester.widget<DamaGame>(find.byType(DamaGame));
    expect(game.setup.mode, SeatMode.solo);
    expect(game.setup.world, WorldId.dzungle);
    expect(game.setup.aiLevel, defaultTuning.meta.aiLevel);
    expect(meta.state.lastWorld, WorldId.dzungle);
    await leave(tester);
  });

  testWidgets('two players naproti; back goes one step; a seat can be freed', (tester) async {
    await tester.runAsync(
      () => meta.update((s) {
        s.addProfile('ovecka', 0);
        s.addProfile('liska', 1);
      }),
    );
    await pumpHome(tester);
    await tap(tester, 'profile-1');
    await tap(tester, 'profile-1'); // the same profile cannot take both seats
    await tap(tester, 'seat-0'); // free A
    await tap(tester, 'profile-2');
    await tap(tester, 'guest');
    await tap(tester, 'next');
    await tap(tester, 'engine-cards');
    expect(find.byKey(const ValueKey('game-pexeso')), findsOneWidget);
    await tap(tester, 'back');
    await tap(tester, 'back');
    expect(find.byKey(const ValueKey('profile-1')), findsOneWidget);
  });

  /// Answers the open parental gate: right from its seed, or wrong.
  Future<void> answerGate(WidgetTester tester, {bool right = true}) async {
    final screen = tester.widget<ParentalGateScreen>(find.byType(ParentalGateScreen));
    final answer = ParentalGate(tuning: defaultTuning.meta.gate, seed: screen.seed).task.answer;
    for (final d in '${right ? answer : answer + 1}'.split('')) {
      await tap(tester, 'gate-$d');
    }
    await tap(tester, 'gate-ok');
  }

  testWidgets('a long press edits; deleting needs the parental gate', (tester) async {
    await tester.runAsync(() => meta.update((s) => s.addProfile('ovecka', 0)));
    await pumpHome(tester);
    await tester.longPress(find.byKey(const ValueKey('profile-1')));
    await tester.pump();
    await tap(tester, 'delete');
    await settle(tester);
    await tap(tester, 'gate-leave'); // a child walks away: nothing is deleted
    await settle(tester);
    expect(meta.state.profiles, hasLength(1));
    await tap(tester, 'delete');
    await settle(tester);
    await answerGate(tester);
    await settle(tester);
    expect(meta.state.profiles, isEmpty);
    expect(find.byKey(const ValueKey('profile-1')), findsNothing);
  });

  testWidgets('the gate waits after the wrong answers and opens only to the right one', (tester) async {
    await tester.runAsync(() => meta.update((s) => s.addProfile('ovecka', 0)));
    await pumpHome(tester);
    await tester.longPress(find.byKey(const ValueKey('profile-1')));
    await tester.pump();
    await tap(tester, 'delete');
    await settle(tester);
    final words = [for (var n = 3; n <= 9; n++) tr('cs', MessageKey.values.byName('num$n'))];
    final q = tester.widget<Text>(find.byKey(const ValueKey('gate-question'))).data!;
    expect(words.where(q.contains), isNotEmpty, reason: 'numbers are written as words');
    expect(RegExp(r'\d').hasMatch(q), isFalse);
    for (var i = 0; i < defaultTuning.meta.gate.attempts; i++) {
      await answerGate(tester, right: false);
    }
    expect(find.text(tr('cs', MessageKey.gateWait)), findsOneWidget);
    expect(tester.widget<GlyphButton>(find.byKey(const ValueKey('gate-ok'))).onTap, isNull);
    await tester.pump(Duration(seconds: defaultTuning.meta.gate.cooldownS + 1));
    expect(find.text(tr('cs', MessageKey.gateWait)), findsNothing);
    await tap(tester, 'gate-leave');
    await settle(tester);
    expect(meta.state.profiles, hasLength(1));
  });

  testWidgets('no add tile once meta.max_profiles are there', (tester) async {
    await tester.runAsync(
      () => meta.update((s) {
        for (var i = 0; i < defaultTuning.meta.maxProfiles; i++) {
          s.addProfile('ovecka', i);
        }
      }),
    );
    await pumpHome(tester);
    expect(find.byKey(const ValueKey('add')), findsNothing);
  });

  testWidgets('the Galerie opens only after a long hold and the parental gate', (tester) async {
    var opened = 0;
    await pumpHome(tester, onGallery: () => opened++);
    await tester.tap(find.byKey(const ValueKey('gallery-hold')));
    await tester.pump();
    expect(opened, 0);
    final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('gallery-hold'))));
    await tester.pump(Duration(milliseconds: defaultTuning.meta.galleryHoldMs + 100));
    await g.up();
    await settle(tester);
    expect(opened, 0, reason: 'the parental gate comes first');
    await answerGate(tester);
    await settle(tester);
    expect(opened, 1);
  });

  testWidgets('"?" shows the rule cards; the lesson runs again in spite of the medal', (tester) async {
    await tester.runAsync(
      () => meta.update((s) {
        s.addProfile('ovecka', 0);
        s.addProfile('liska', 1);
        s.recordTutorial(1, GameId.dama);
        s.recordTutorial(2, GameId.dama);
      }),
    );
    await pumpHome(tester);
    expect(find.byKey(const ValueKey('rules')), findsNothing);
    for (final k in ['profile-1', 'profile-2', 'next', 'engine-board', 'game-dama']) {
      await tap(tester, k);
    }
    await tap(tester, 'rules');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(tr('cs', RulesScreen.cards(GameId.dama).first)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rules-lesson')));
    await settle(tester);
    final game = tester.widget<DamaGame>(find.byType(DamaGame));
    expect(game.setup.tutorial, isTrue);

    // from the pause: the cards without the lesson, turned to the player at the top
    game.setup.onRules!(Seat.b);
    await settle(tester);
    expect(find.byKey(const ValueKey('rules-lesson')), findsNothing);
    final turned = find.ancestor(of: find.byType(RulesScreen), matching: find.byType(RotatedBox));
    expect(tester.widget<RotatedBox>(turned.first).quarterTurns, 2);
    await tester.tap(find.byKey(const ValueKey('rules-back')));
    await settle(tester);
    expect(find.byType(RulesScreen), findsNothing);
    expect(find.byType(DamaGame), findsOneWidget);
    await leave(tester);
  });

  testWidgets('a finished game fills stats and the album; a finished tutorial gives the medal', (tester) async {
    await tester.runAsync(
      () => meta.update((s) {
        s.addProfile('ovecka', 0);
        s.addProfile('liska', 1);
      }),
    );
    await pumpHome(tester);
    Future<DamaGame> launch() async {
      for (final k in ['profile-1', 'profile-2', 'next', 'engine-board', 'game-dama']) {
        await tap(tester, k);
      }
      await tester.tap(find.byKey(const ValueKey('world-dzungle')));
      await settle(tester);
      return tester.widget<DamaGame>(find.byType(DamaGame));
    }

    var game = await launch();
    expect(game.setup.mode, SeatMode.naproti);
    expect(game.setup.tutorial, isTrue, reason: 'nobody has the medal yet');
    await tester.runAsync(() async {
      game.setup.onTutorialDone!();
      game.setup.onFinished!(Seat.b);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(meta.state.medals(1), {GameId.dama});
    expect(meta.state.medals(2), {GameId.dama});
    expect(meta.state.stats(1, GameId.dama), const GameStats(played: 1, lost: 1));
    expect(meta.state.stats(2, GameId.dama), const GameStats(played: 1, won: 1));
    expect(meta.state.hasSticker(1, GameId.dama, WorldId.dzungle), isTrue);

    // back home: the next dama starts without the tutorial; the album shows the sticker
    await leave(tester);
    await pumpHome(tester);
    game = await launch();
    expect(game.setup.tutorial, isFalse);
    await leave(tester);
    await pumpHome(tester);
    await tap(tester, 'profile-2');
    await tap(tester, 'album');
    await settle(tester);
    expect(find.byKey(const ValueKey('medal-dama')), findsOneWidget);
    expect(find.byKey(const ValueKey('sticker-dama@dzungle')), findsOneWidget);
    await tap(tester, 'album-1');
    expect(find.byKey(const ValueKey('medal-dama')), findsOneWidget);
  });

  testWidgets('a tournament of 3 runs to the shared ceremony', (tester) async {
    await tester.runAsync(
      () => meta.update((s) {
        s.addProfile('ovecka', 0);
        s.addProfile('liska', 1);
      }),
    );
    await pumpHome(tester);
    for (final k in ['profile-1', 'profile-2', 'next', 'tournament']) {
      await tap(tester, k);
    }
    expect(tester.widget<GlyphButton>(find.byKey(const ValueKey('tour-start'))).onTap, isNull);
    await tap(tester, 'kind-board');
    await tap(tester, 'length-3');
    await tap(tester, 'tour-start');
    for (final winner in [Seat.b, null, Seat.b]) {
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      final game = tester.widget(find.byWidgetPredicate((w) => w.runtimeType.toString().endsWith('Game'))) as dynamic;
      final setup = game.setup as TableSetup;
      expect(gameCatalog[setup.game]!.engine, EngineId.board);
      await tester.runAsync(() async {
        setup.onFinished!(winner);
        setup.onFinished!(Seat.a); // a rematch is not counted
      });
      (game.onExit as VoidCallback)();
      await settle(tester);
    }
    final pw = defaultTuning.meta.pointsWin, pd = defaultTuning.meta.pointsDraw;
    expect(tester.widget<Text>(find.byKey(const ValueKey('points-a'))).data, '$pd');
    expect(tester.widget<Text>(find.byKey(const ValueKey('points-b'))).data, '${2 * pw + pd}');
    expect(
      tester.getSize(find.byKey(const ValueKey('cup-b'))).width,
      greaterThan(tester.getSize(find.byKey(const ValueKey('cup-a'))).width),
    );
    await tap(tester, 'tour-done');
    expect(find.byKey(const ValueKey('tournament')), findsOneWidget);
    await leave(tester);
  });

  testWidgets('locked games and worlds open the shop at their pack; bought packs play', (tester) async {
    await tester.runAsync(() => meta.update((s) => s.addProfile('ovecka', 0)));
    final offers = <String?>[];
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => avatars ??= await AvatarArt.load());
    Future<void> pump() async {
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          pageRouteBuilder: <T>(s, b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
          home: HomeScreen(
            tuning: defaultTuning,
            locale: 'cs',
            meta: meta,
            launcher: launcher,
            avatars: avatars,
            random: math.Random(1),
            onUnlock: (_, pack) async => offers.add(pack),
          ),
        ),
      );
      await tester.pump();
    }

    await pump();
    for (final k in ['profile-1', 'guide', 'next']) {
      await tap(tester, k);
    }
    await tap(tester, 'shop');
    expect(offers, [null], reason: 'the shop tile opens the shop at the top, no gate');
    await tap(tester, 'engine-board');
    Finder lockOf(String key) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: find.byKey(const ValueKey('lock')));
    expect(gameCatalog[GameId.dama]!.free, isTrue);
    expect(lockOf('game-dama'), findsNothing);
    expect(lockOf('game-mlyn'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-mlyn')));
    await settle(tester);
    expect(offers.last, 'board');
    expect(find.byKey(const ValueKey('world-farma')), findsNothing, reason: 'a locked game does not start');

    await tap(tester, 'game-dama');
    expect(lockOf('world-farma'), findsNothing);
    expect(lockOf('world-dzungle'), findsNothing);
    expect(lockOf('world-ocean'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('world-ocean')));
    await settle(tester);
    expect(offers.last, 'world_ocean');

    await tester.runAsync(() => meta.update((s) => s.packs.addAll(['board', 'world_ocean'])));
    await tap(tester, 'back');
    expect(lockOf('game-mlyn'), findsNothing, reason: 'the board pack opens every board game');
    await tap(tester, 'game-mlyn');
    expect(lockOf('world-ocean'), findsNothing);
    expect(lockOf('world-led'), findsOneWidget);

    await tester.runAsync(() => meta.update((s) => s.unlocked = true));
    await tap(tester, 'back');
    expect(find.byKey(const ValueKey('lock')), findsNothing);
  });
}
