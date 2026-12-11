import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';

import 'pack.dart';
import 'source.dart';

/// The default babble voice of [role] (`tuning.yaml` → `sound.voices`).
String roleVoice(Role role, TuningSoundVoices v) => switch (role) {
  Role.pawn => v.pawn,
  Role.runner => v.runner,
  Role.heavy => v.heavy,
  Role.sage => v.sage,
  Role.queen => v.queen,
  Role.king => v.king,
  Role.critter => v.critter,
  Role.racer => v.racer,
};

/// The art of one world: reads its pack lazily, falls back by role (9.2) and by tier (7.1), and keeps decoded
/// sheets within a memory budget (`tuning.yaml` → `skin.cache_mb`).
///
/// A missing file never fails a game: the request answers null and the caller draws L0.
class Skin {
  Skin._(this.pack, this._source, this.cacheBytes);

  /// Opens the world pack in [source]; without a source or a readable world.json the skin is empty (all L0).
  static Future<Skin> open(String worldId, PackSource? source, {Tuning? tuning, int? cacheBytes}) async {
    final budget = cacheBytes ?? (tuning ?? defaultTuning).skin.cacheMb * 1024 * 1024;
    final raw = source == null ? null : await source.bytes('world.json');
    if (raw == null) return Skin._(WorldPack.empty(worldId), null, budget);
    try {
      final pack = WorldPack.fromJson(jsonDecode(utf8.decode(raw)) as Map<String, dynamic>);
      return Skin._(pack, source, budget);
    } on FormatException {
      return Skin._(WorldPack.empty(worldId), null, budget);
    }
  }

  /// An empty skin (tests, worlds without a pack).
  factory Skin.empty(String worldId) => Skin._(WorldPack.empty(worldId), null, 0);

  final WorldPack pack;
  final PackSource? _source;
  final int cacheBytes;

  final Map<String, SpriteSheet?> _cache = {};
  final Set<String> _pinned = {};

  int get cachedBytes => _cache.values.fold(0, (s, v) => s + (v?.bytes ?? 0));
  int get cachedCount => _cache.values.whereType<SpriteSheet>().length;

  /// Marks the start of a new scene (game start, world switch): sheets of the previous scene may be evicted.
  void beginScene() => _pinned.clear();

  /// The tier a figure will have once loaded (L0 when the world lacks the role and its fallbacks).
  FigureTier figureTier(int? team, Role role) {
    final m = pack.member(team, role);
    return m == null ? FigureTier.l0 : (pack.tiers[m.id] ?? FigureTier.l0);
  }

  /// The sheet of the figure playing [role] for [team], or null for L0.
  Future<SpriteSheet?> figure(int? team, Role role) async {
    final m = pack.member(team, role);
    if (m == null || figureTier(team, role) == FigureTier.l0) return null;
    return _sheet('figures/${m.id}', 'figure.json', const ['still.png', 'still.webp']);
  }

  /// The live picture of [role] for [team] (7.5), or null for L0.
  Future<SpriteSheet?> portrait(int? team, Role role) async {
    final m = pack.member(team, role);
    if (m == null || (pack.portraitTiers[m.id] ?? FigureTier.l0) == FigureTier.l0) return null;
    return _sheet('portraits/${m.id}', 'portrait.json', const ['still.webp', 'still.png']);
  }

  /// The still picture of the cast member [id] (profile avatars, specs/meta.md), or null when the pack has none.
  Future<ui.Image?> castPortrait(String id) async {
    if (!pack.cast.any((m) => m.id == id) || (pack.portraitTiers[id] ?? FigureTier.l0) == FigureTier.l0) return null;
    final sheet = await _sheet('portraits/$id', 'portrait.json', const ['still.webp', 'still.png']);
    return sheet?.still;
  }

  /// The still of a guide in pack-guides (world `guides`, `portraits/<guide id>/`, specs/pack.md), or null when the
  /// pack has none: the guide is then drawn by code (L0, `GuideAvatar`).
  Future<ui.Image?> guidePortrait(GuideId guide) async {
    if ((pack.portraitTiers[guide.id] ?? FigureTier.l0) == FigureTier.l0) return null;
    final sheet = await _sheet('portraits/${guide.id}', 'portrait.json', const ['still.webp', 'still.png']);
    return sheet?.still;
  }

  /// The die sheet of [type] (d4 … d20, color), or null when the dice are drawn by code.
  Future<SpriteSheet?> die(String type) async {
    if (!pack.slots.containsKey('dice.$type')) return null;
    return _sheet('dice/$type', 'dice.json', const []);
  }

  /// The world's sounds (`audio.<name>` slots, 9.2) as Ogg bytes by name; they replace the code placeholders.
  Future<Map<String, Uint8List>> sounds() async {
    final out = <String, Uint8List>{};
    for (final e in pack.slots.entries) {
      if (!e.key.startsWith('audio.')) continue;
      final raw = await _source?.bytes(e.value);
      if (raw != null) out[e.key.substring(6)] = raw;
    }
    return out;
  }

  /// The babble syllables of [voice] (7.4), empty when this pack has none.
  Future<List<Uint8List>> babble(String voice) async {
    final out = <Uint8List>[];
    for (var i = 1; i <= (pack.babble[voice] ?? 0); i++) {
      final raw = await _source?.bytes('babble/$voice/${i.toString().padLeft(2, '0')}.ogg');
      if (raw != null) out.add(raw);
    }
    return out;
  }

  /// The babble voice of the figure playing [role] for [team]: the cast's `voice`, else the role default from
  /// `tuning.yaml` → `sound.voices`.
  String voiceOf(int? team, Role role, TuningSoundVoices voices) {
    final v = pack.member(team, role)?.voice ?? '';
    if (v.isNotEmpty) return v;
    return roleVoice(role, voices);
  }

  /// A flat image slot such as `board.light` or `props.ball` (9.2).
  Future<ui.Image?> image(String slot) async {
    final path = pack.slots[slot];
    if (path == null || _source == null) return null;
    final key = 'slot:$slot';
    _pinned.add(key);
    if (_cache.containsKey(key)) return _cache[key]?.still;
    final img = await _decode(path);
    _put(
      key,
      img == null
          ? null
          : SpriteSheet(
              still: img,
              frame: Size(img.width.toDouble(), img.height.toDouble()),
              pivot: const Offset(0.5, 0.5),
            ),
    );
    return img;
  }

  Future<SpriteSheet?> _sheet(String dir, String metaName, List<String> stills) async {
    final key = dir;
    _pinned.add(key);
    if (_cache.containsKey(key)) return _cache[key];
    final sheet = await _load(dir, metaName, stills);
    _put(key, sheet);
    return sheet;
  }

  Future<SpriteSheet?> _load(String dir, String metaName, List<String> stills) async {
    final raw = await _source?.bytes('$dir/$metaName');
    if (raw == null) return null;
    final SheetMeta meta;
    try {
      meta = SheetMeta.fromJson(jsonDecode(utf8.decode(raw)) as Map<String, dynamic>);
    } on Object {
      return null;
    }
    final frame = Size(meta.size.$1, meta.size.$2);
    final pivot = Offset(meta.pivot.$1, meta.pivot.$2);
    final pages = <ui.Image>[];
    if (meta.tier == FigureTier.l2) {
      for (var i = 0; i < meta.pages; i++) {
        final page = await _decodeAny('$dir/atlas_$i', const ['webp', 'png']);
        if (page == null) {
          for (final p in pages) {
            p.dispose();
          }
          pages.clear();
          break; // L2 → L1
        }
        pages.add(page);
      }
    }
    ui.Image? still;
    for (final s in stills) {
      still = await _decode('$dir/$s');
      if (still != null) break;
    }
    if (still == null && pages.isNotEmpty) {
      // Dice have no still: the first roll frame stands in for it.
      final first = SpriteSheet(still: pages.first, frame: frame, pivot: pivot, pages: pages, grid: meta.grid);
      still = await _crop(pages.first, first.source(0));
    }
    if (still == null) {
      for (final p in pages) {
        p.dispose();
      }
      return null; // L1 → L0
    }
    return SpriteSheet(
      still: still,
      frame: frame,
      pivot: pivot,
      pages: pages,
      grid: meta.grid,
      fps: meta.fps,
      clips: pages.isEmpty ? const {} : meta.clips,
    );
  }

  void _put(String key, SpriteSheet? sheet) {
    _cache[key] = sheet;
    // Evict the oldest sheets not used in this scene until the budget fits.
    while (cachedBytes > cacheBytes) {
      final victim = _cache.keys.firstWhere((k) => !_pinned.contains(k) && _cache[k] != null, orElse: () => '');
      if (victim.isEmpty) break;
      _cache.remove(victim)?.dispose();
    }
  }

  Future<ui.Image?> _decodeAny(String base, List<String> exts) async {
    for (final e in exts) {
      final img = await _decode('$base.$e');
      if (img != null) return img;
    }
    return null;
  }

  Future<ui.Image?> _decode(String path) async {
    final Uint8List? raw = await _source?.bytes(path);
    if (raw == null) return null;
    try {
      final codec = await ui.instantiateImageCodec(raw);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } on Object {
      return null;
    }
  }

  Future<ui.Image> _crop(ui.Image page, Rect src) async {
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(page, src, Offset.zero & src.size, Paint());
    return rec.endRecording().toImageSync(src.width.round(), src.height.round());
  }

  /// Releases every decoded image.
  void dispose() {
    for (final s in _cache.values) {
      s?.dispose();
    }
    _cache.clear();
    _pinned.clear();
  }
}
