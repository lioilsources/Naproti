import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/liveops.dart';
import 'package:ol1n_liveops/ol1n_liveops.dart';

class _NoDialog implements ReviewPlatform {
  int asked = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> requestReview() async => asked++;

  @override
  Future<void> openStoreListing({String? appStoreId}) async {}
}

void main() {
  late Directory dir;
  late DateTime now;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('naproti_liveops');
    now = DateTime(2026, 12, 20, 12);
  });
  tearDown(() {
    Ol1nLiveOps.resetForTest();
    dir.deleteSync(recursive: true);
  });

  test('the file store keeps values across opens and survives a broken file', () async {
    final file = File('${dir.path}/meta/liveops.json');
    final a = FileLiveOpsStore(file);
    await a.write('liveops_x', '1');
    await a.write('liveops_y', '2');
    await a.remove('liveops_y');
    final b = FileLiveOpsStore(file);
    expect(await b.read('liveops_x'), '1');
    expect(await b.read('liveops_y'), isNull);

    file.writeAsStringSync('{broken');
    final c = FileLiveOpsStore(file);
    expect(await c.read('liveops_x'), isNull);
    await c.write('liveops_x', '3');
    expect(await FileLiveOpsStore(file).read('liveops_x'), '3');
  });

  Future<(MemoryLiveOpsStore, _NoDialog)> start(Map<String, String> saved) async {
    final store = MemoryLiveOpsStore(saved);
    final platform = _NoDialog();
    await Ol1nLiveOps.init(
      LiveOpsConfig(app: liveOpsApp, appVersion: '0.11.0', store: store, kids: liveOpsKids),
      platform: platform,
      clock: () => now,
      reviewDelay: Duration.zero,
      observeLifecycle: false,
    );
    return (store, platform);
  }

  test('a finished game on the first day counts, but shows no dialog', () async {
    final (store, platform) = await start({});
    now = now.add(const Duration(minutes: 5));
    expect(gameFinished(), ReviewVerdict.fewActiveDays);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(store.values[LiveOpsReview.kCoreActions], '1');
    expect(platform.asked, 0);
  });

  test('a regular player gets the native dialog after a finished game, once', () async {
    final today = liveOpsDay(now);
    final (_, platform) = await start({
      LiveOpsReview.kInstallDay: '${today - 10}',
      LiveOpsReview.kActiveDays: '5',
      LiveOpsReview.kLastActiveDay: '${today - 1}',
      LiveOpsReview.kCoreActions: '9',
      LiveOpsReview.kVersion: '0.11.0',
      LiveOpsReview.kVersionDays: '4',
    });
    now = now.add(const Duration(minutes: 5));
    expect(gameFinished(), ReviewVerdict.ok);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(gameFinished(), ReviewVerdict.recentRequest);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(platform.asked, 1);
  });
}
