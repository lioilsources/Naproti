import 'dart:convert';
import 'dart:io';

import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('meta_test'));
  tearDown(() => dir.delete(recursive: true));

  File meta() => File('${dir.path}/meta.json');

  group('state', () {
    test('profiles up to meta.max_profiles, ids never reused', () {
      final s = MetaState(maxProfiles: defaultTuning.meta.maxProfiles);
      final ids = [for (var i = 0; i < defaultTuning.meta.maxProfiles; i++) s.addProfile('ovecka', i).id];
      expect(ids, [1, 2, 3, 4, 5, 6]);
      expect(() => s.addProfile('sova', 0), throwsA(isA<ProfilesFull>()));
      s.removeProfile(6);
      expect(s.addProfile('sova', 0).id, 7);
    });

    test('a finished game gives stats and a sticker to each profile at the table', () {
      final s = MetaState();
      final a = s.addProfile('ovecka', 0).id, b = s.addProfile('sova', 1).id;
      final fresh = s.recordGame(game: GameId.dama, world: WorldId.ocean, seats: {'a': a, 'b': b}, winner: 'a');
      expect(fresh, {a, b});
      expect(s.stats(a, GameId.dama), const GameStats(played: 1, won: 1));
      expect(s.stats(b, GameId.dama), const GameStats(played: 1, lost: 1));
      expect(s.hasSticker(b, GameId.dama, WorldId.ocean), isTrue);
      expect(s.hasSticker(b, GameId.dama, WorldId.farma), isFalse);

      // the same game in the same world adds no sticker; a guest seat collects nothing
      expect(
        s.recordGame(game: GameId.dama, world: WorldId.ocean, seats: {'a': a, 'b': null}, winner: 'draw'),
        isEmpty,
      );
      expect(s.stats(a, GameId.dama), const GameStats(played: 2, won: 1, draw: 1));
      expect(s.stickers(a), {(game: GameId.dama, world: WorldId.ocean)});
    });

    test('a tutorial gives one medal per game', () {
      final s = MetaState();
      final a = s.addProfile('ovecka', 0).id;
      expect(s.recordTutorial(a, GameId.pexeso), isTrue);
      expect(s.recordTutorial(a, GameId.pexeso), isFalse);
      expect(s.recordTutorial(99, GameId.pexeso), isFalse);
      expect(s.medals(a), {GameId.pexeso});
    });

    test('removing a profile drops its stats, stickers and medals', () {
      final s = MetaState();
      final a = s.addProfile('ovecka', 0).id;
      s.recordGame(game: GameId.dama, world: WorldId.farma, seats: {'a': a}, winner: 'b');
      s.recordTutorial(a, GameId.dama);
      s.removeProfile(a);
      final json = s.toJson();
      expect(json['stats'], isEmpty);
      expect(json['stickers'], isEmpty);
      expect(json['medals'], isEmpty);
    });

    test('JSON round trip drops unknown games, worlds and profiles', () {
      final s = MetaState();
      final a = s.addProfile('ovecka', 2).id;
      s.recordGame(game: GameId.pexeso, world: WorldId.led, seats: {'b': a}, winner: 'b');
      s.recordTutorial(a, GameId.dama);
      s.lastWorld = WorldId.led;
      s.unlocked = true;
      s.packs.addAll(['world_led', 'board']);
      final json = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
      (json['stats'] as Map)['$a']['zzz'] = {'played': 1};
      (json['stickers'] as Map)['$a'].addAll(['zzz@farma', 'dama@zzz', 'bad']);
      (json['medals'] as Map)['42'] = ['dama'];
      final back = MetaState.fromJson(json);
      expect(back.profiles, s.profiles);
      expect(back.stats(a, GameId.pexeso), const GameStats(played: 1, won: 1));
      expect(back.stickers(a), {(game: GameId.pexeso, world: WorldId.led)});
      expect(back.medals(a), {GameId.dama});
      expect(back.lastWorld, WorldId.led);
      expect(back.unlocked, isTrue);
      expect(back.packs, {'board', 'world_led'});
      expect(back.toJson(), s.toJson());
      expect(back.addProfile('sova', 0).id, a + 1);
    });
  });

  group('store', () {
    test('saves atomically and reads back', () async {
      final store = await MetaStore.open(dir);
      final p = await store.update((s) => s.addProfile('ovecka', 1));
      await store.update((s) => s.recordGame(game: GameId.had, world: WorldId.dino, seats: {'a': p.id}, winner: 'a'));
      expect(File('${meta().path}.tmp').existsSync(), isFalse);
      final again = await MetaStore.open(dir);
      expect(again.state.profiles, [p]);
      expect(again.state.hasSticker(p.id, GameId.had, WorldId.dino), isTrue);
    });

    test('a broken file moves to meta.json.bad and the state starts empty', () async {
      await meta().writeAsString('{"version": 1, "profiles": ');
      final store = await MetaStore.open(dir);
      expect(store.state.profiles, isEmpty);
      expect(File('${meta().path}.bad').readAsStringSync(), startsWith('{"version"'));
      await meta().writeAsString('{"version": 1, "profiles": [{"id": "x"}]}');
      expect((await MetaStore.open(dir)).state.profiles, isEmpty);
      expect(meta().existsSync(), isFalse);
    });

    test('a newer version is never overwritten', () async {
      const newer = '{"version": 99, "profiles": [], "future": true}';
      await meta().writeAsString(newer);
      final store = await MetaStore.open(dir);
      expect(store.readOnly, isTrue);
      await store.update((s) => s.addProfile('ovecka', 0));
      expect(store.state.profiles, hasLength(1));
      expect(meta().readAsStringSync(), newer);
    });

    test('saves run in order', () async {
      final store = await MetaStore.open(dir);
      await Future.wait([for (var i = 0; i < 5; i++) store.update((s) => s.addProfile('ovecka', i))]);
      final again = await MetaStore.open(dir);
      expect(again.state.profiles.map((p) => p.color), [0, 1, 2, 3, 4]);
    });
  });
}
