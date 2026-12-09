import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:naproti/src/home/avatar.dart';
import 'package:naproti/src/home/home.dart';
import 'package:naproti/src/launcher.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart' show SeatMode;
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
    await tester.tap(find.byKey(const ValueKey('world-ocean')));
    await settle(tester);
    expect(find.byType(DamaGame), findsOneWidget);
    final game = tester.widget<DamaGame>(find.byType(DamaGame));
    expect(game.setup.mode, SeatMode.solo);
    expect(game.setup.world, WorldId.ocean);
    expect(game.setup.aiLevel, defaultTuning.meta.aiLevel);
    expect(meta.state.lastWorld, WorldId.ocean);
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

  testWidgets('a long press edits; deleting asks once more', (tester) async {
    await tester.runAsync(() => meta.update((s) => s.addProfile('ovecka', 0)));
    await pumpHome(tester);
    await tester.longPress(find.byKey(const ValueKey('profile-1')));
    await tester.pump();
    await tap(tester, 'delete');
    await tester.tap(find.byKey(const ValueKey('delete-yes')));
    await settle(tester);
    expect(meta.state.profiles, isEmpty);
    expect(find.byKey(const ValueKey('profile-1')), findsNothing);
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

  testWidgets('the Galerie opens only after a long hold', (tester) async {
    var opened = 0;
    await pumpHome(tester, onGallery: () => opened++);
    await tester.tap(find.byKey(const ValueKey('gallery-hold')));
    await tester.pump();
    expect(opened, 0);
    final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('gallery-hold'))));
    await tester.pump(Duration(milliseconds: defaultTuning.meta.galleryHoldMs + 100));
    await g.up();
    expect(opened, 1);
  });
}
