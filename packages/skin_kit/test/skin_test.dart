import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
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
      expect((await skin.image('board.light'))!.width, 8);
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
}
