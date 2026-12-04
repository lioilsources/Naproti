import 'package:figure_kit/figure_kit.dart';

/// Pack format version this code reads (specs/pack.md).
const packFormatVersion = 2;

/// One character of a world (`cast` in world.json).
class CastMember {
  const CastMember({required this.id, required this.team, required this.role, this.voice = ''});

  factory CastMember.fromJson(Map<String, dynamic> j) => CastMember(
    id: j['id'] as String,
    team: switch (j['team']) {
      'a' => 0,
      'b' => 1,
      _ => null,
    },
    role: Role.values.byName(j['role'] as String),
    voice: (j['voice'] as String?) ?? '',
  );

  final String id;

  /// 0 = team A, 1 = team B, null = neutral.
  final int? team;
  final Role role;
  final String voice;
}

/// Tier strings of the pack mapped to [FigureTier].
FigureTier tierOf(String? s) => switch (s) {
  'L2' => FigureTier.l2,
  'L1' => FigureTier.l1,
  _ => FigureTier.l0,
};

/// world.json of a pack.
class WorldPack {
  WorldPack({
    required this.id,
    required this.version,
    required this.density,
    required this.teamColors,
    required this.cast,
    required this.tiers,
    required this.portraitTiers,
    required this.slots,
    required this.materials,
    this.babble = const {},
  });

  factory WorldPack.fromJson(Map<String, dynamic> j) {
    final teams = (j['teams'] as Map<String, dynamic>? ?? {});
    return WorldPack(
      id: j['id'] as String,
      version: j['version'] as int,
      density: j['density'] as String,
      teamColors: {
        for (final e in teams.entries)
          (e.key == 'a' ? 0 : 1): _hex((e.value as Map<String, dynamic>)['color'] as String),
      },
      // pack-guides casts role `guide`: guides are found by id (`Skin.guidePortrait`), not as a world role.
      cast: [
        for (final m in j['cast'] as List)
          if (_roles.contains((m as Map<String, dynamic>)['role'])) CastMember.fromJson(m),
      ],
      tiers: {for (final e in (j['tiers'] as Map<String, dynamic>? ?? {}).entries) e.key: tierOf(e.value as String)},
      portraitTiers: {
        for (final e in (j['portraits'] as Map<String, dynamic>? ?? {}).entries) e.key: tierOf(e.value as String),
      },
      slots: {for (final e in (j['slots'] as Map<String, dynamic>? ?? {}).entries) e.key: e.value as String},
      materials: {for (final e in (j['materials'] as Map<String, dynamic>? ?? {}).entries) e.key: e.value as String},
      babble: {for (final e in (j['babble'] as Map<String, dynamic>? ?? {}).entries) e.key: e.value as int},
    );
  }

  static final _roles = {for (final r in Role.values) r.name};

  /// A world with no pack yet: everything is drawn by code (L0).
  factory WorldPack.empty(String id) => WorldPack(
    id: id,
    version: 0,
    density: '1x',
    teamColors: const {},
    cast: const [],
    tiers: const {},
    portraitTiers: const {},
    slots: const {},
    materials: const {},
  );

  final String id;
  final int version;
  final String density;

  /// ARGB colours of the teams, keyed 0 (A) and 1 (B).
  final Map<int, int> teamColors;
  final List<CastMember> cast;
  final Map<String, FigureTier> tiers;
  final Map<String, FigureTier> portraitTiers;
  final Map<String, String> slots;
  final Map<String, String> materials;

  /// Babble syllables per voice (pack-guides only, 7.4): `babble/<voice>/01.ogg` … .
  final Map<String, int> babble;

  /// The cast member playing [role] for [team], with the substitution order of 9.2:
  /// queen → king → heavy → pawn; runner and sage fall back to pawn. Neutral roles have no fallback.
  CastMember? member(int? team, Role role) {
    for (final r in fallbackChain(role)) {
      for (final m in cast) {
        if (m.role == r && m.team == team) return m;
      }
    }
    return null;
  }
}

/// Roles tried in order when a world lacks [role] (NAPROTI_PLAN 9.2).
List<Role> fallbackChain(Role role) => switch (role) {
  Role.queen => const [Role.queen, Role.king, Role.heavy, Role.pawn],
  Role.king => const [Role.king, Role.heavy, Role.pawn],
  Role.heavy => const [Role.heavy, Role.pawn],
  Role.runner => const [Role.runner, Role.pawn],
  Role.sage => const [Role.sage, Role.pawn],
  Role.pawn => const [Role.pawn],
  Role.critter => const [Role.critter],
  Role.racer => const [Role.racer],
};

/// figure.json, portrait.json and dice.json share this shape (specs/pack.md).
class SheetMeta {
  SheetMeta({
    required this.tier,
    required this.size,
    this.pivot = (0.5, 0.5),
    this.fps = 0,
    this.pages = 0,
    this.grid = (0, 0),
    this.clips = const {},
  });

  factory SheetMeta.fromJson(Map<String, dynamic> j) {
    final clips = <String, SheetClip>{};
    for (final e in (j['clips'] as Map<String, dynamic>? ?? {}).entries) {
      final c = e.value as Map<String, dynamic>;
      clips[e.key] = SheetClip([for (final f in c['frames'] as List) f as int], loop: c['loop'] as bool? ?? false);
    }
    // dice.json: roll and faces become clips "roll" and "face_<n>".
    if (j['roll'] != null) {
      clips['roll'] = SheetClip([for (final f in j['roll'] as List) f as int], loop: true);
      for (final e in (j['faces'] as Map<String, dynamic>).entries) {
        clips['face_${e.key}'] = SheetClip([for (final f in e.value as List) f as int]);
      }
    }
    final size = j['size'] as List;
    final pivot = j['pivot'] as List?;
    final grid = j['grid'] as List?;
    return SheetMeta(
      tier: j['roll'] != null ? FigureTier.l2 : tierOf(j['tier'] as String?),
      size: ((size[0] as num).toDouble(), (size[1] as num).toDouble()),
      pivot: pivot == null ? (0.5, 0.5) : ((pivot[0] as num).toDouble(), (pivot[1] as num).toDouble()),
      fps: j['fps'] as int? ?? 0,
      pages: j['pages'] as int? ?? 0,
      grid: grid == null ? (0, 0) : (grid[0] as int, grid[1] as int),
      clips: clips,
    );
  }

  final FigureTier tier;
  final (double, double) size;
  final (double, double) pivot;
  final int fps;
  final int pages;
  final (int, int) grid;
  final Map<String, SheetClip> clips;
}

int _hex(String s) => 0xFF000000 | int.parse(s.substring(1), radix: 16);
