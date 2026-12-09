import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';

Future<Uint8List> png(int w, int h, Color c) async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = c);
  final img = rec.endRecording().toImageSync(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

Uint8List js(Object o) => Uint8List.fromList(utf8.encode(jsonEncode(o)));

Map<String, Object> world({Map<String, String>? tiers}) => {
  'id': 'farma',
  'version': 1,
  'density': '1x',
  'teams': {
    'a': {'color': '#F2EDE4'},
    'b': {'color': '#D2553F'},
  },
  'cast': [
    {'id': 'ovecka', 'team': 'a', 'role': 'pawn', 'voice': 'maly'},
    {'id': 'kohout', 'team': 'a', 'role': 'king', 'voice': 'velky'},
    {'id': 'lisak_malo', 'team': 'b', 'role': 'pawn', 'voice': 'pisklavy'},
    {'id': 'lis', 'team': 'b', 'role': 'king', 'voice': 'brucoun'},
    {'id': 'snek', 'team': '', 'role': 'racer', 'voice': 'bublavy'},
  ],
  'tiers': tiers ?? {'ovecka': 'L2', 'kohout': 'L1', 'lisak_malo': 'L0', 'lis': 'L1', 'snek': 'L0'},
  'portraits': {'ovecka': 'L1'},
  'slots': {'board.light': 'board/light.png'},
  'materials': {'board': 'dřevo'},
};

/// ovecka: L2 with 6 frames on a 2×2 grid (2 pages); kohout and lis: L1.
Future<Map<String, Uint8List>> files() async => {
  'world.json': js(world()),
  'figures/ovecka/figure.json': js({
    'tier': 'L2',
    'class': 'B',
    'pivot': [0.5, 0.96],
    'size': [32, 48],
    'fps': 12,
    'pages': 2,
    'grid': [2, 2],
    'clips': {
      'idle': {
        'frames': [0, 1, 2],
        'loop': true,
      },
      'hop': {
        'frames': [3, 4, 5],
        'loop': false,
      },
    },
  }),
  'figures/ovecka/still.png': await png(32, 48, const Color(0xFFFFFFFF)),
  'figures/ovecka/atlas_0.png': await png(64, 96, const Color(0xFF00FF00)),
  'figures/ovecka/atlas_1.png': await png(64, 48, const Color(0xFF0000FF)),
  'figures/kohout/figure.json': js({
    'tier': 'L1',
    'class': 'A',
    'pivot': [0.5, 0.95],
    'size': [40, 48],
  }),
  'figures/kohout/still.png': await png(40, 48, const Color(0xFFFF0000)),
  'figures/lis/figure.json': js({
    'tier': 'L1',
    'class': 'A',
    'pivot': [0.5, 0.95],
    'size': [40, 48],
  }),
  'figures/lis/still.png': await png(40, 48, const Color(0xFFAA0000)),
  'portraits/ovecka/portrait.json': js({
    'tier': 'L1',
    'class': 'P2',
    'size': [16, 22],
  }),
  'portraits/ovecka/still.png': await png(16, 22, const Color(0xFFEEEEEE)),
  'board/light.png': await png(8, 8, const Color(0xFFE8D2A6)),
};

void main() {
  test('no pack means L0 everywhere', () async {
    final skin = await Skin.open('dzungle', null);
    expect(skin.pack.version, 0);
    expect(skin.figureTier(0, Role.king), FigureTier.l0);
    expect(await skin.figure(0, Role.king), isNull);
    expect(await skin.image('board.light'), isNull);
  });

  test('roles fall back queen → king → heavy → pawn', () {
    final pack = WorldPack.fromJson(world());
    expect(pack.member(1, Role.queen)!.id, 'lis');
    expect(pack.member(1, Role.heavy)!.id, 'lisak_malo');
    expect(pack.member(0, Role.runner)!.id, 'ovecka');
    expect(pack.member(null, Role.racer)!.id, 'snek');
    expect(pack.member(null, Role.critter), isNull);
    expect(pack.teamColors[1], 0xFFD2553F);
  });

  testWidgets('L2 figure loads pages and clips; L1 has only a still', (tester) async {
    await tester.runAsync(() async {
      final skin = await Skin.open('farma', MemoryPackSource(await files()));
      final sheep = (await skin.figure(0, Role.pawn))!;
      expect(sheep.animated, isTrue);
      expect(sheep.pages.length, 2);
      expect(sheep.frameAt('idle', 0.3), 0); // 0.3 s at 12 fps = step 3 of a 3-frame loop
      expect(sheep.frameAt('idle', 0.1), 1);
      expect(sheep.frameAt('hop', 10), 5); // one-shot holds the last frame
      expect(sheep.source(4), const Rect.fromLTWH(0, 0, 32, 48)); // 4 frames per page: frame 4 opens page 1
      expect(sheep.source(5), const Rect.fromLTWH(32, 0, 32, 48));
      expect(identical(sheep.page(5), sheep.pages[1]), isTrue);
      expect(sheep.pivot, const Offset(0.5, 0.96));

      // queen of team A falls back to the king (kohout, L1)
      final queen = (await skin.figure(0, Role.queen))!;
      expect(queen.animated, isFalse);
      expect(queen.still.width, 40);

      // lisak_malo is L0 in world.json: no request reaches the source
      expect(await skin.figure(1, Role.pawn), isNull);
      expect(await skin.portrait(0, Role.pawn), isNotNull);
      // profile avatars read portraits by cast id
      expect((await skin.castPortrait('ovecka'))!.width, 16);
      expect(await skin.castPortrait('kohout'), isNull);
      expect(await skin.castPortrait('nikdo'), isNull);
      expect((await skin.image('board.light'))!.width, 8);
      skin.dispose();
    });
  });

  testWidgets('pack-guides gives a guide still; a guide without one stays L0', (tester) async {
    await tester.runAsync(() async {
      final skin = await Skin.open(
        'guides',
        MemoryPackSource({
          'world.json': js({
            'id': 'guides',
            'version': 1,
            'density': '1x',
            'cast': [
              {'id': 'sova', 'role': 'guide', 'voice': 'velky'},
            ],
            'portraits': {'sova': 'L1'},
          }),
          'portraits/sova/portrait.json': js({
            'tier': 'L1',
            'class': 'A',
            'size': [16, 22],
          }),
          'portraits/sova/still.png': await png(16, 22, const Color(0xFF8A6A4A)),
        }),
      );
      expect(skin.pack.cast, isEmpty); // role `guide` is not a world role
      expect((await skin.guidePortrait(GuideId.sova))!.width, 16);
      expect(await skin.guidePortrait(GuideId.bobr), isNull);
      skin.dispose();
    });
  });

  testWidgets('a missing atlas page drops to L1, a missing still to L0', (tester) async {
    await tester.runAsync(() async {
      final f = await files();
      f.remove('figures/ovecka/atlas_1.png');
      f.remove('figures/kohout/still.png');
      final skin = await Skin.open('farma', MemoryPackSource(f));
      final sheep = (await skin.figure(0, Role.pawn))!;
      expect(sheep.animated, isFalse);
      expect(sheep.pages, isEmpty);
      expect(await skin.figure(0, Role.king), isNull);
      skin.dispose();
    });
  });

  testWidgets('sheets of an old scene are evicted over budget', (tester) async {
    await tester.runAsync(() async {
      final skin = await Skin.open('farma', MemoryPackSource(await files()), cacheBytes: 40 * 48 * 4 + 100);
      await skin.figure(0, Role.king); // kohout 40×48
      expect(skin.cachedCount, 1);
      skin.beginScene();
      await skin.figure(1, Role.king); // lis 40×48 – kohout must go
      expect(skin.cachedCount, 1);
      // within one scene nothing in use is evicted, even over budget
      await skin.figure(0, Role.king);
      expect(skin.cachedCount, 2);
      skin.dispose();
      expect(skin.cachedCount, 0);
    });
  });

  testWidgets('switching worlds releases the previous world\'s sheets (M6-A4)', (tester) async {
    await tester.runAsync(() async {
      final pack = await files();
      final opened = <String>[];
      final skins = WorldSkins((id) {
        opened.add(id);
        return Skin.open(id, MemoryPackSource(pack));
      });
      final farma = await skins.of('farma');
      final still = (await farma.figure(0, Role.king))!.still;
      expect(farma.cachedCount, 1);
      expect(await skins.of('farma'), same(farma));
      expect(opened, ['farma']);

      final ocean = await skins.of('ocean');
      expect(ocean, isNot(same(farma)));
      expect(skins.world, 'ocean');
      expect(farma.cachedCount, 0);
      expect(still.debugDisposed, isTrue);

      await ocean.figure(0, Role.king);
      skins.forget('farma'); // another world: nothing happens
      expect(ocean.cachedCount, 1);
      skins.forget('ocean'); // its pack was removed
      expect(ocean.cachedCount, 0);
      expect(skins.world, isNull);
      await skins.of('ocean');
      expect(opened, ['farma', 'ocean', 'ocean']);
      skins.dispose();
    });
  });

  testWidgets('the cache never keeps more than its budget across scenes', (tester) async {
    await tester.runAsync(() async {
      final skin = await Skin.open('farma', MemoryPackSource(await files()), cacheBytes: 40 * 48 * 4 + 100);
      for (var i = 0; i < 6; i++) {
        skin.beginScene();
        await skin.figure(i % 2, Role.king);
        expect(skin.cachedBytes, lessThanOrEqualTo(skin.cacheBytes));
      }
      skin.dispose();
    });
  });

  group('sound', () {
    test('world sounds, babble and voices', () async {
      final w = world()..['slots'] = {'audio.place': 'audio/place.ogg', 'board.light': 'board/light.png'};
      w['babble'] = {'maly': 2};
      final skin = await Skin.open(
        'farma',
        MemoryPackSource({
          'world.json': js(w),
          'audio/place.ogg': Uint8List.fromList([1, 2]),
          'babble/maly/01.ogg': Uint8List.fromList([3]),
          'babble/maly/02.ogg': Uint8List.fromList([4]),
        }),
      );
      expect((await skin.sounds()).keys, ['place']);
      expect((await skin.babble('maly')).map((b) => b.first), [3, 4]);
      expect(await skin.babble('robot'), isEmpty);
      final voices = defaultTuning.sound.voices;
      expect(skin.voiceOf(1, Role.king, voices), 'brucoun'); // from the cast
      expect(skin.voiceOf(null, Role.critter, voices), voices.critter); // nobody cast: the role default
      expect(Skin.empty('farma').voiceOf(0, Role.pawn, voices), voices.pawn);
    });

    test('a voice pack lists its lines and reads them on demand', () async {
      final v = await VoicePack.open(
        MemoryPackSource({
          'voice.json': js({
            'lang': 'cs',
            'version': 1,
            'lines': {'ovecky_t1': 'lines/ovecky_t1.ogg'},
          }),
          'lines/ovecky_t1.ogg': Uint8List.fromList([9]),
        }),
      );
      expect(v!.lang, 'cs');
      expect(v.has('ovecky_t1'), isTrue);
      expect(await v.line('ovecky_t1'), [9]);
      expect(await v.line('hintBlock'), isNull);
      expect(await VoicePack.open(MemoryPackSource({})), isNull);
    });
  });
}
