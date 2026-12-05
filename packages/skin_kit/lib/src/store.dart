import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'source.dart';

/// Streams the bytes at [url]; throws (or errors the stream) when the download fails. The app passes an HTTP
/// implementation, tests a fake one, so this package never opens the network itself (R10, specs/pack.md).
typedef PackFetch = Stream<List<int>> Function(Uri url);

/// Released packs: name → sha256 and size of the zip (`packs.lock`, embedded as `packsLock` by `naproti gen`).
typedef PackLock = Map<String, ({String sha256, int bytes})>;

/// A download that cannot be installed (no pack, network error, wrong size or sha256, bad zip).
class PackInstallException implements Exception {
  const PackInstallException(this.message);

  final String message;

  @override
  String toString() => 'PackInstallException: $message';
}

/// The pack density for a display whose shorter side has [shortestSidePx] physical pixels
/// (`tuning.yaml` → `skin.pack_2x_min_px`, specs/pack.md).
String packDensity(double shortestSidePx, int min2xPx) => shortestSidePx >= min2xPx ? '2x' : '1x';

/// Downloaded world packs in one directory (`<app support>/packs`, specs/pack.md → Stahování).
///
/// Layout: `<world>/` holds an unpacked pack plus `.pack` with its name; `.tmp-<world>/` and `.old-<world>/` exist
/// only during [install] and are swept by [open]. Bundled packs always win over downloaded ones.
class PackStore {
  PackStore({
    required this.dir,
    required this.fetch,
    required this.lock,
    required this.urlTemplate,
    required this.density,
    this.bundled = const {},
  });

  /// Creates [dir] if needed and removes leftovers of interrupted installs.
  static Future<PackStore> open({
    required Directory dir,
    required PackFetch fetch,
    required PackLock lock,
    required String urlTemplate,
    required String density,
    Map<String, PackSource> bundled = const {},
  }) async {
    final store = PackStore(
      dir: dir,
      fetch: fetch,
      lock: lock,
      urlTemplate: urlTemplate,
      density: density,
      bundled: bundled,
    );
    await dir.create(recursive: true);
    await for (final e in dir.list()) {
      final name = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (e is Directory && (name.startsWith('.tmp-') || name.startsWith('.old-'))) {
        await e.delete(recursive: true);
      }
    }
    return store;
  }

  final Directory dir;
  final PackFetch fetch;
  final PackLock lock;
  final String urlTemplate;

  /// `1x` or `2x` ([packDensity]).
  final String density;

  /// Packs shipped with the app by world id (Farma); they are never downloaded or removed.
  final Map<String, PackSource> bundled;

  static final _worldId = RegExp(r'^[a-z0-9_]+$');
  static const _marker = '.pack';

  bool isBundled(String world) => bundled.containsKey(world);

  /// The pack to download for [world]: the highest version of the device density, else of the other density;
  /// null when packs.lock has none.
  String? packFor(String world) {
    if (!_worldId.hasMatch(world)) return null;
    final re = RegExp('^pack-$world-(\\d+)-(1x|2x)\$');
    String? best;
    var bestRank = -1;
    for (final name in lock.keys) {
      final m = re.firstMatch(name);
      if (m == null) continue;
      final rank = int.parse(m.group(1)!) * 2 + (m.group(2) == density ? 1 : 0);
      if (rank > bestRank) (best, bestRank) = (name, rank);
    }
    return best;
  }

  /// Whether [world] can be downloaded: not bundled and released in packs.lock.
  bool canDownload(String world) => !isBundled(world) && packFor(world) != null;

  /// The download address of pack [name] from the template (`{tag}` drops the density of a world pack).
  Uri urlOf(String name) {
    final tag = name.replaceFirst(RegExp(r'-(1x|2x)$'), '');
    return Uri.parse(urlTemplate.replaceAll('{tag}', tag).replaceAll('{name}', name));
  }

  Directory _worldDir(String world) => Directory('${dir.path}/$world');

  /// Installed downloaded packs: world id → pack name.
  Future<Map<String, String>> installed() async {
    final out = <String, String>{};
    if (!await dir.exists()) return out;
    await for (final e in dir.list()) {
      if (e is! Directory) continue;
      final world = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (!_worldId.hasMatch(world)) continue;
      final marker = File('${e.path}/$_marker');
      if (await marker.exists()) out[world] = (await marker.readAsString()).trim();
    }
    return out;
  }

  /// Where the art of [world] comes from: the bundled pack, else the downloaded one, else null (L0).
  Future<PackSource?> sourceFor(String world) async {
    final b = bundled[world];
    if (b != null) return b;
    if (!_worldId.hasMatch(world)) return null;
    final d = _worldDir(world);
    return await File('${d.path}/$_marker').exists() ? FilePackSource(d) : null;
  }

  /// Downloads, verifies and unpacks the pack of [world]; emits progress 0–1 and ends with 1.0.
  /// Any failure errors the stream with [PackInstallException] and leaves the previous state untouched.
  Stream<double> install(String world) async* {
    if (isBundled(world)) throw PackInstallException('$world is bundled with the app');
    final name = packFor(world);
    if (name == null) throw PackInstallException('$world has no released pack');
    final want = lock[name]!;
    final tmp = Directory('${dir.path}/.tmp-$world');
    if (await tmp.exists()) await tmp.delete(recursive: true);
    await tmp.create(recursive: true);
    try {
      final zip = File('${tmp.path}/$name.zip');
      final sink = zip.openWrite();
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      var got = 0;
      try {
        await for (final chunk in fetch(urlOf(name))) {
          got += chunk.length;
          if (got > want.bytes) throw PackInstallException('$name is larger than ${want.bytes} bytes');
          hasher.add(chunk);
          sink.add(chunk);
          yield got / want.bytes;
        }
      } on PackInstallException {
        rethrow;
      } on Object catch (e) {
        throw PackInstallException('$name: download failed ($e)');
      } finally {
        await sink.close();
      }
      hasher.close();
      if (got != want.bytes) throw PackInstallException('$name has $got bytes, packs.lock says ${want.bytes}');
      if (digest.value.toString() != want.sha256) throw PackInstallException('$name: sha256 differs from packs.lock');

      final out = Directory('${tmp.path}/unpacked');
      await _unzip(zip, name, out);
      if (!await File('${out.path}/world.json').exists()) throw PackInstallException('$name has no world.json');
      await File('${out.path}/$_marker').writeAsString(name);

      final dest = _worldDir(world);
      final old = Directory('${dir.path}/.old-$world');
      if (await old.exists()) await old.delete(recursive: true);
      if (await dest.exists()) await dest.rename(old.path);
      await out.rename(dest.path);
      if (await old.exists()) await old.delete(recursive: true);
      yield 1.0;
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  }

  /// Deletes the downloaded pack of [world]; the world is L0 again. Bundled packs stay.
  Future<void> remove(String world) async {
    if (isBundled(world) || !_worldId.hasMatch(world)) return;
    final d = _worldDir(world);
    if (await d.exists()) await d.delete(recursive: true);
  }

  /// Unpacks [zip] into [out], dropping the root folder `<name>/` (`naproti art pack` zips the folder).
  static Future<void> _unzip(File zip, String name, Directory out) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(await zip.readAsBytes(), verify: true);
    } on Object catch (e) {
      throw PackInstallException('$name is not a valid zip ($e)');
    }
    await out.create(recursive: true);
    for (final f in archive.files) {
      if (!f.isFile) continue;
      final rel = f.name.startsWith('$name/') ? f.name.substring(name.length + 1) : f.name;
      final parts = rel.split('/');
      if (rel.isEmpty ||
          rel.startsWith('/') ||
          rel.contains('\\') ||
          rel.contains(':') ||
          parts.any((p) => p.isEmpty || p == '.' || p == '..')) {
        throw PackInstallException('$name: unsafe entry ${f.name}');
      }
      final target = File('${out.path}/$rel');
      await target.parent.create(recursive: true);
      await target.writeAsBytes(f.content, flush: true);
    }
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;

  Digest get value => _value!;

  @override
  void add(Digest data) => _value = data;

  @override
  void close() {}
}
