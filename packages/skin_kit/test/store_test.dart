import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin_kit/skin_kit.dart';

const template = 'https://example.org/download/{tag}/{name}.zip';

/// A pack zip as `naproti art pack` writes it: every file under the root folder `<name>/`.
Uint8List packZip(String name, Map<String, String> files) {
  final a = Archive();
  for (final e in files.entries) {
    a.addFile(ArchiveFile.bytes('$name/${e.key}', utf8.encode(e.value)));
  }
  return ZipEncoder().encodeBytes(a);
}

String worldJson(String id) => jsonEncode({'id': id, 'version': 1, 'density': '1x', 'cast': <Object>[]});

void main() {
  late Directory dir;
  final requested = <Uri>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pack_store_test');
    requested.clear();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// A store whose fetch serves [zips] by pack name in small chunks, without network.
  Future<PackStore> store(
    Map<String, Uint8List> zips, {
    PackLock? lock,
    Map<String, PackSource> bundled = const {},
    String density = '1x',
  }) => PackStore.open(
    dir: Directory('${dir.path}/packs'),
    fetch: (url) async* {
      requested.add(url);
      final name = url.pathSegments.last.replaceFirst('.zip', '');
      final z = zips[name];
      if (z == null) throw const SocketException('offline');
      for (var i = 0; i < z.length; i += 64) {
        yield z.sublist(i, i + 64 > z.length ? z.length : i + 64);
      }
    },
    lock:
        lock ??
        {for (final e in zips.entries) e.key: (sha256: sha256.convert(e.value).toString(), bytes: e.value.length)},
    urlTemplate: template,
    density: density,
    bundled: bundled,
  );

  Future<List<String>> leftovers() async => [
    for (final e in Directory('${dir.path}/packs').listSync()) e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
  ];

  test('installs a verified pack atomically and serves it as a source', () async {
    final zip = packZip('pack-dzungle-1-1x', {'world.json': worldJson('dzungle'), 'board/light.webp': 'img'});
    final s = await store({'pack-dzungle-1-1x': zip});
    expect(s.canDownload('dzungle'), isTrue);
    expect(await s.sourceFor('dzungle'), isNull);

    final progress = await s.install('dzungle').toList();
    expect(progress.last, 1.0);
    expect(progress.length, greaterThan(2));
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
    expect(requested.single.toString(), 'https://example.org/download/pack-dzungle-1/pack-dzungle-1-1x.zip');
    expect(await s.installed(), {'dzungle': 'pack-dzungle-1-1x'});
    expect(await leftovers(), ['dzungle']);

    final src = (await s.sourceFor('dzungle'))!;
    expect(utf8.decode((await src.bytes('board/light.webp'))!), 'img');
    final skin = await Skin.open('dzungle', src);
    expect(skin.pack.id, 'dzungle');
  });

  test('a sha256 mismatch is rejected and leaves nothing behind', () async {
    final zip = packZip('pack-ocean-1-1x', {'world.json': worldJson('ocean')});
    final s = await store({'pack-ocean-1-1x': zip}, lock: {'pack-ocean-1-1x': (sha256: '0' * 64, bytes: zip.length)});
    await expectLater(s.install('ocean').drain<void>(), throwsA(isA<PackInstallException>()));
    expect(await s.installed(), isEmpty);
    expect(await s.sourceFor('ocean'), isNull);
    expect(await leftovers(), isEmpty);
  });

  test('a wrong size and a failed download are rejected and keep the previous pack', () async {
    final v1 = packZip('pack-led-1-1x', {'world.json': worldJson('led')});
    final s = await store({'pack-led-1-1x': v1});
    await s.install('led').drain<void>();

    final offline = await store(const {}, lock: {'pack-led-2-1x': (sha256: '0' * 64, bytes: 10)});
    await expectLater(offline.install('led').drain<void>(), throwsA(isA<PackInstallException>()));
    final short = await store(
      {'pack-led-2-1x': v1},
      lock: {'pack-led-2-1x': (sha256: sha256.convert(v1).toString(), bytes: v1.length + 1)},
    );
    await expectLater(short.install('led').drain<void>(), throwsA(isA<PackInstallException>()));
    expect(await s.installed(), {'led': 'pack-led-1-1x'});
    expect(await leftovers(), ['led']);
  });

  test('a zip entry escaping the pack is rejected', () async {
    final a = Archive()
      ..addFile(ArchiveFile.bytes('pack-hrad-1-1x/world.json', utf8.encode(worldJson('hrad'))))
      ..addFile(ArchiveFile.bytes('pack-hrad-1-1x/../../evil.txt', utf8.encode('x')));
    final s = await store({'pack-hrad-1-1x': ZipEncoder().encodeBytes(a)});
    await expectLater(s.install('hrad').drain<void>(), throwsA(isA<PackInstallException>()));
    expect(await leftovers(), isEmpty);
    expect(File('${dir.path}/evil.txt').existsSync(), isFalse);
  });

  test('remove deletes a downloaded pack and the world is L0 again', () async {
    final zip = packZip('pack-dino-1-1x', {'world.json': worldJson('dino')});
    final s = await store({'pack-dino-1-1x': zip});
    await s.install('dino').drain<void>();
    await s.remove('dino');
    expect(await s.installed(), isEmpty);
    expect(await s.sourceFor('dino'), isNull);
    expect((await Skin.open('dino', await s.sourceFor('dino'))).pack.version, 0);
  });

  test('bundled packs win and are never downloaded or removed', () async {
    final bundledSrc = MemoryPackSource({'world.json': Uint8List.fromList(utf8.encode(worldJson('farma')))});
    final zip = packZip('pack-farma-2-1x', {'world.json': worldJson('farma')});
    final s = await store({'pack-farma-2-1x': zip}, bundled: {'farma': bundledSrc});
    expect(s.canDownload('farma'), isFalse);
    expect(await s.sourceFor('farma'), same(bundledSrc));
    await expectLater(s.install('farma').drain<void>(), throwsA(isA<PackInstallException>()));
    expect(requested, isEmpty);
    await s.remove('farma');
    expect(await s.sourceFor('farma'), same(bundledSrc));
  });

  test('picks the newest version of the device density and hides unknown worlds', () async {
    final h = (sha256: '0' * 64, bytes: 1);
    final s = await store(
      const {},
      lock: {'pack-vesmir-1-2x': h, 'pack-vesmir-2-1x': h, 'pack-vesmir-2-2x': h, 'pack-voice-cs-1': h},
      density: '2x',
    );
    expect(s.packFor('vesmir'), 'pack-vesmir-2-2x');
    expect(s.urlOf('pack-voice-cs-1').toString(), 'https://example.org/download/pack-voice-cs-1/pack-voice-cs-1.zip');
    final one = await store(const {}, lock: {'pack-vesmir-1-2x': h});
    expect(one.packFor('vesmir'), 'pack-vesmir-1-2x');
    expect(s.canDownload('zahrada'), isFalse);
    expect(s.canDownload('../x'), isFalse);
    expect(packDensity(1080, 1200), '1x');
    expect(packDensity(1536, 1200), '2x');
  });

  test('open sweeps leftovers of an interrupted install', () async {
    Directory('${dir.path}/packs/.tmp-cukrarna').createSync(recursive: true);
    Directory('${dir.path}/packs/.old-cukrarna').createSync(recursive: true);
    await store(const {});
    expect(await leftovers(), isEmpty);
  });
}
