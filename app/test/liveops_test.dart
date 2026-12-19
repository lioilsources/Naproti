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

  setUp(() => dir = Directory.systemTemp.createTempSync('naproti_liveops'));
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

  test('a finished game is a core action and never shows the dialog to a child', () async {
    final store = MemoryLiveOpsStore();
    final platform = _NoDialog();
    await Ol1nLiveOps.init(
      LiveOpsConfig(app: liveOpsApp, appVersion: '0.11.0', store: store, kids: liveOpsKids),
      platform: platform,
      observeLifecycle: false,
    );
    final verdict = gameFinished();
    expect(verdict, ReviewVerdict.kidsOutsideParentZone);
    await Future<void>.delayed(Duration.zero);
    expect(store.values[LiveOpsReview.kCoreActions], '1');
    expect(platform.asked, 0);
  });
}
