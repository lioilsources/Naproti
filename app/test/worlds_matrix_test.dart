import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/gallery.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:skin_kit/testing.dart';
import 'package:table_kit/table_kit.dart';

/// M6 world matrix (NAPROTI_PLAN 15, "test 500 kombinací"): every playable game starts in every world of the
/// catalog without an exception. Farma uses the real bundled pack, the other worlds a synthetic in-memory pack
/// (skin_kit/testing.dart) until @L40S delivers them; one more pass runs with no pack at all (pure L0).
const screen = Size(400, 860);

/// Where a world's skin comes from in this test.
Future<Skin> openTestSkin(WidgetTester tester, WorldId? world) async {
  if (world == null) return Skin.empty(WorldId.farma.id);
  final source = world == WorldId.farma
      ? FilePackSource(Directory('assets/packs/farma'))
      : syntheticPack(world.id);
  return (await tester.runAsync(() => Skin.open(world.id, source, tuning: defaultTuning)))!;
}

Future<void> pumpGameInWorld(WidgetTester tester, GameId id, WorldId? world) async {
  final reason = '${id.id} in ${world?.id ?? 'no pack'}';
  final skin = await openTestSkin(tester, world);
  if (world != null) expect(skin.pack.id, world.id, reason: reason);
  final setup = TableSetup(tuning: defaultTuning, locale: 'cs', world: world ?? WorldId.farma);
  final game = playableGames[id]!(setup, () {}, skin);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: screen),
      child: Directionality(textDirection: TextDirection.ltr, child: game),
    ),
  );
  // Let the pack images decode (real IO) and the first frames with the art paint.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull, reason: reason);
  expect(find.byWidget(game), findsOneWidget, reason: reason);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
  expect(tester.takeException(), isNull, reason: '$reason (teardown)');
  skin.dispose();
}

void main() {
  test('the matrix covers 50 games × 10 worlds', () {
    expect(playableGames, hasLength(50));
    expect(WorldId.values, hasLength(10));
    final files = syntheticPackFiles('dzungle');
    expect(files['world.json'], isNotNull);
    expect(files.keys.where((k) => k.startsWith('figures/') && k.endsWith('/still.png')), hasLength(14));
  });

  for (final id in playableGames.keys) {
    testWidgets('${id.id} starts in every world and without a pack', (tester) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final world in [...WorldId.values, null]) {
        await pumpGameInWorld(tester, id, world);
      }
    });
  }
}
