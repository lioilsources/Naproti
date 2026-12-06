import 'dart:io';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';

/// The only network code of the app: downloads one pack zip. It runs from the world picker after a tap,
/// never during a game (R10, specs/pack.md → Stahování).
Stream<List<int>> httpFetch(Uri url) async* {
  final client = http.Client();
  try {
    final res = await client.send(http.Request('GET', url));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: url);
    yield* res.stream;
  } finally {
    client.close();
  }
}

/// World packs bundled with the app; they win over downloads.
final Map<String, PackSource> bundledPacks = {WorldId.farma.id: AssetPackSource('assets/packs/farma')};

/// The store of downloaded worlds in the app support directory, density by the display (specs/pack.md).
Future<PackStore> openPackStore(Tuning tuning) async {
  final support = await getApplicationSupportDirectory();
  final displays = ui.PlatformDispatcher.instance.displays;
  final px = displays.isEmpty ? 0.0 : displays.first.size.shortestSide;
  return PackStore.open(
    dir: Directory('${support.path}/packs'),
    fetch: httpFetch,
    lock: packsLock,
    urlTemplate: packsUrl,
    density: packDensity(px, tuning.skin.pack2xMinPx),
    bundled: bundledPacks,
  );
}
