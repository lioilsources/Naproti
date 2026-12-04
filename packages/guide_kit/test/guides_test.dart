import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

void main() {
  test('every one of the 50 games has the guide of its category (5.1)', () {
    expect(GameId.values, hasLength(50));
    final count = <GuideId, int>{};
    for (final g in GameId.values) {
      final guide = Guide.forGame(g);
      final engine = gameCatalog[g]!.engine;
      expect(guide.engines, contains(engine), reason: g.id);
      count[guide.id] = (count[guide.id] ?? 0) + 1;
    }
    expect(count, {GuideId.sova: 15, GuideId.lisak: 9, GuideId.zajic: 7, GuideId.bobr: 13, GuideId.veverka: 6});
    expect(Guide.forGame(GameId.dama).id, GuideId.sova);
    expect(Guide.forGame(GameId.prsi).id, GuideId.lisak);
    expect(Guide.forGame(GameId.kostky).id, GuideId.zajic);
    expect(Guide.forGame(GameId.hokej).id, GuideId.bobr);
    expect(Guide.forGame(GameId.kulicky).id, GuideId.bobr);
    expect(Guide.forGame(GameId.posuvne).id, GuideId.veverka);
  });

  test('each guide has a name, its own voice and a pool of about 40 lines in every locale', () {
    final voices = <String>{};
    for (final g in Guide.all) {
      for (final loc in messageLocales) {
        expect(tr(loc, g.nameKey), isNotEmpty);
      }
      voices.add(g.voice(defaultTuning));
      final lines = [for (final l in g.pool.values) ...l];
      expect(lines.length, inInclusiveRange(35, 45), reason: g.id.id);
      for (final label in ['won', 'lost', 'draw', 'nearWin', 'comeback', 'streak']) {
        expect(g.pool[label], isNotEmpty, reason: '${g.id.id} $label');
      }
      for (final k in lines) {
        for (final loc in messageLocales) {
          expect(tr(loc, k), isNotEmpty, reason: '$loc ${k.key}');
        }
      }
    }
    expect(voices, hasLength(5));
  });

  test('game lines are few and belong to a known event', () {
    for (final e in gameComments.entries) {
      final n = e.value.values.fold(0, (s, l) => s + l.length);
      expect(n, inInclusiveRange(1, 12), reason: e.key.id);
      for (final label in e.value.keys) {
        expect(
          [for (final t in GameEventType.values) t.name],
          contains(label.split('.').first),
          reason: '${e.key.id} $label',
        );
      }
    }
    expect(gameComments.keys, containsAll([GameId.ovecky, GameId.zajic]));
  });

  testWidgets('every guide paints an L0 portrait', (tester) async {
    for (final g in GuideId.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: GuideAvatar(guide: g, size: 96)),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(GuideAvatar), findsOneWidget);
    }
  });
}
