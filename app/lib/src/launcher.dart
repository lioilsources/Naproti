import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:sound_kit/sound_kit.dart';

import 'audio.dart';
import 'packs.dart';

/// A world's pack: bundled with the app (`assets/packs/<world>/`), else downloaded into [store] (specs/pack.md);
/// a world without one is L0.
Future<Skin> openSkin(WorldId world, Tuning tuning, [PackStore? store]) async =>
    Skin.open(world.id, store != null ? await store.sourceFor(world.id) : bundledPacks[world.id], tuning: tuning);

/// The guides' stills from pack-guides when it is bundled (`assets/packs/guides/`, specs/pack.md); empty = L0.
Future<Map<GuideId, ui.Image>> loadGuideArt(Skin guides) async => {
  for (final g in GuideId.values) g: ?await guides.guidePortrait(g),
};

/// What every way into a game shares (home and Galerie): one open world (`WorldSkins`, M6-A4), the guides' art,
/// and the store of downloaded worlds with the state of a running download.
class GameLauncher extends ChangeNotifier {
  GameLauncher({required this.tuning, this.sound = const SilentSound(), this.openStore = true}) {
    if (openStore) _openStore();
  }

  final Tuning tuning;
  final TableSound sound;

  /// False in tests: no app support directory, bundled worlds only.
  final bool openStore;

  late final WorldSkins _skins = WorldSkins(
    (id) => openSkin(WorldId.values.firstWhere((w) => w.id == id), tuning, _store),
  );
  Skin? _guides;
  Map<GuideId, ui.Image> guideArt = const {};

  /// Downloaded worlds (specs/pack.md → Stahování); null until opened or when the app support dir is unavailable.
  PackStore? _store;
  PackStore? get store => _store;
  Set<String> installed = const {};

  /// The world being downloaded and its progress 0–1; games do not start meanwhile (R10).
  WorldId? busy;
  double progress = 0;
  WorldId? failed;

  Future<void> _openStore() async {
    try {
      final store = await openPackStore(tuning);
      installed = (await store.installed()).keys.toSet();
      _store = store;
      notifyListeners();
    } on Object {
      // no app support dir (e.g. tests): bundled worlds only, the rest is L0
    }
  }

  /// Whether [world] plays with its own art: bundled or downloaded.
  bool hasPack(WorldId world) => bundledPacks.containsKey(world.id) || installed.contains(world.id);

  /// Whether [world] can be downloaded now (released in packs.lock, not yet here).
  bool canDownload(WorldId world) {
    final store = _store;
    return store != null && !hasPack(world) && store.canDownload(world.id);
  }

  Future<void> download(WorldId world) async {
    final store = _store;
    if (store == null || busy != null) return;
    busy = world;
    progress = 0;
    failed = null;
    notifyListeners();
    final props = {'world': world.id};
    final flow = Telemetry.flow('download', props, () => props);
    try {
      await for (final p in store.install(world.id)) {
        progress = p;
        notifyListeners();
      }
      _skins.forget(world.id);
      installed = (await store.installed()).keys.toSet();
      flow.end('ok', props);
    } on Object {
      failed = world;
      flow.end('error', props);
      Telemetry.errorShown('download_failed');
    }
    busy = null;
    notifyListeners();
  }

  Future<void> remove(WorldId world) async {
    final store = _store;
    if (store == null || busy != null) return;
    _skins.forget(world.id);
    await store.remove(world.id);
    installed = (await store.installed()).keys.toSet();
    notifyListeners();
  }

  /// The skin of [world] with its sounds in use and the guides' art loaded; the previous world is released.
  Future<Skin> prepare(WorldId world) async {
    await ensureGuides();
    final skin = await _skins.of(world.id);
    await useWorldSounds(sound, skin);
    return skin;
  }

  /// Loads the guides' stills once (pack-guides); home shows them on the category page.
  Future<void> ensureGuides() => _guidesLoad ??= _loadGuides();
  Future<void>? _guidesLoad;

  Future<void> _loadGuides() async {
    _guides = await Skin.open('guides', AssetPackSource('assets/packs/guides'), tuning: tuning);
    guideArt = await loadGuideArt(_guides!);
    notifyListeners();
  }

  @override
  void dispose() {
    _skins.dispose();
    _guides?.dispose();
    super.dispose();
  }
}
