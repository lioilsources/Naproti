import 'package:shared_gen/shared_gen.dart';

/// A local player (specs/meta.md, Profily): no name, only an avatar id and a colour index.
class Profile {
  const Profile({required this.id, required this.avatar, required this.color});

  final int id;
  final String avatar;
  final int color;

  Profile copyWith({String? avatar, int? color}) =>
      Profile(id: id, avatar: avatar ?? this.avatar, color: color ?? this.color);

  Map<String, Object> toJson() => {'id': id, 'avatar': avatar, 'color': color};

  @override
  bool operator ==(Object other) =>
      other is Profile && other.id == id && other.avatar == avatar && other.color == color;

  @override
  int get hashCode => Object.hash(id, avatar, color);
}

/// Finished games of one profile in one game.
class GameStats {
  const GameStats({this.played = 0, this.won = 0, this.lost = 0, this.draw = 0});

  final int played, won, lost, draw;

  GameStats add(GameOutcome o) => GameStats(
    played: played + 1,
    won: won + (o == GameOutcome.won ? 1 : 0),
    lost: lost + (o == GameOutcome.lost ? 1 : 0),
    draw: draw + (o == GameOutcome.draw ? 1 : 0),
  );

  Map<String, int> toJson() => {'played': played, 'won': won, 'lost': lost, 'draw': draw};

  static GameStats fromJson(Object? j) {
    if (j is! Map) return const GameStats();
    int v(String k) => j[k] is int && (j[k] as int) >= 0 ? j[k] as int : 0;
    return GameStats(played: v('played'), won: v('won'), lost: v('lost'), draw: v('draw'));
  }

  @override
  bool operator ==(Object other) =>
      other is GameStats && other.played == played && other.won == won && other.lost == lost && other.draw == draw;

  @override
  int get hashCode => Object.hash(played, won, lost, draw);
}

enum GameOutcome { won, lost, draw }

/// A sticker of the album: [game] finished in [world].
typedef Sticker = ({GameId game, WorldId world});

String stickerKey(Sticker s) => '${s.game.id}@${s.world.id}';

/// Thrown when a profile cannot be added (all `meta.max_profiles` slots taken).
class ProfilesFull implements Exception {
  const ProfilesFull(this.max);
  final int max;
  @override
  String toString() => 'ProfilesFull($max)';
}

/// Everything in meta.json (specs/meta.md, Úložiště). Mutable; [MetaStore] saves it after every change.
class MetaState {
  MetaState({this.maxProfiles = 6});

  static const int version = 1;

  final int maxProfiles;
  int _nextId = 1;
  final List<Profile> _profiles = [];
  final Map<int, Map<GameId, GameStats>> _stats = {};
  final Map<int, Set<String>> _stickers = {};
  final Map<int, Set<GameId>> _medals = {};
  WorldId? lastWorld;
  bool unlocked = false;

  /// Bought packs of the shop (a category of games or a world, specs/meta.md, Odemčení); [unlocked] is the
  /// purchase of everything.
  final Set<String> packs = {};

  List<Profile> get profiles => List.unmodifiable(_profiles);
  bool get full => _profiles.length >= maxProfiles;
  Profile? profile(int id) => _profiles.where((p) => p.id == id).firstOrNull;

  Profile addProfile(String avatar, int color) {
    if (full) throw ProfilesFull(maxProfiles);
    final p = Profile(id: _nextId++, avatar: avatar, color: color);
    _profiles.add(p);
    return p;
  }

  void updateProfile(Profile p) {
    final i = _profiles.indexWhere((q) => q.id == p.id);
    if (i < 0) throw ArgumentError('no profile ${p.id}');
    _profiles[i] = p;
  }

  /// Removes the profile with its stats, stickers and medals; its id is never reused.
  void removeProfile(int id) {
    _profiles.removeWhere((p) => p.id == id);
    _stats.remove(id);
    _stickers.remove(id);
    _medals.remove(id);
  }

  GameStats stats(int profile, GameId game) => _stats[profile]?[game] ?? const GameStats();

  Set<Sticker> stickers(int profile) => {for (final k in _stickers[profile] ?? const <String>{}) ?_parseSticker(k)};

  bool hasSticker(int profile, GameId game, WorldId world) =>
      _stickers[profile]?.contains(stickerKey((game: game, world: world))) ?? false;

  Set<GameId> medals(int profile) => Set.unmodifiable(_medals[profile] ?? const <GameId>{});

  /// A finished game (specs/meta.md, Statistiky, Album): stats and a sticker for every profile at the table.
  /// [seats] maps seat ids `a`, `b` to a profile id or null (guest, AI); [winner] is `a`, `b` or `draw`.
  /// Returns the profiles that got a new sticker.
  Set<int> recordGame({
    required GameId game,
    required WorldId world,
    required Map<String, int?> seats,
    required String winner,
  }) {
    final fresh = <int>{};
    for (final e in seats.entries) {
      final id = e.value;
      if (id == null || profile(id) == null) continue;
      final outcome = winner == 'draw'
          ? GameOutcome.draw
          : winner == e.key
          ? GameOutcome.won
          : GameOutcome.lost;
      final byGame = _stats.putIfAbsent(id, () => {});
      byGame[game] = (byGame[game] ?? const GameStats()).add(outcome);
      if (_stickers.putIfAbsent(id, () => {}).add(stickerKey((game: game, world: world)))) fresh.add(id);
    }
    return fresh;
  }

  /// A finished tutorial: the guide's medal for [game]. Returns whether it is new.
  bool recordTutorial(int profile, GameId game) {
    if (this.profile(profile) == null) return false;
    return _medals.putIfAbsent(profile, () => {}).add(game);
  }

  Map<String, Object?> toJson() {
    List<int> ids(Iterable<int> keys) => keys.where((k) => profile(k) != null).toList()..sort();
    return {
      'version': version,
      'nextProfileId': _nextId,
      'profiles': [for (final p in _profiles) p.toJson()],
      'stats': {
        for (final id in ids(_stats.keys))
          '$id': {
            for (final g in GameId.values)
              if (_stats[id]![g] != null) g.id: _stats[id]![g]!.toJson(),
          },
      },
      'stickers': {for (final id in ids(_stickers.keys)) '$id': _stickers[id]!.toList()..sort()},
      'medals': {for (final id in ids(_medals.keys)) '$id': _medals[id]!.map((g) => g.id).toList()..sort()},
      'lastWorld': lastWorld?.id,
      'unlock': {'full': unlocked, 'packs': packs.toList()..sort()},
    };
  }

  /// Reads meta.json of [version] 1. Unknown games, worlds and profiles are dropped; a wrong shape throws
  /// [FormatException].
  static MetaState fromJson(Object? json, {int maxProfiles = 6}) {
    if (json is! Map) throw const FormatException('meta.json is not an object');
    final s = MetaState(maxProfiles: maxProfiles);
    final profiles = json['profiles'];
    if (profiles is! List) throw const FormatException('profiles must be a list');
    for (final p in profiles) {
      if (p is! Map || p['id'] is! int || p['avatar'] is! String || p['color'] is! int) {
        throw const FormatException('bad profile');
      }
      final id = p['id'] as int;
      if (id <= 0 || s.profile(id) != null || s._profiles.length >= maxProfiles) continue;
      s._profiles.add(Profile(id: id, avatar: p['avatar'] as String, color: p['color'] as int));
    }
    final maxId = s._profiles.fold(0, (m, p) => p.id > m ? p.id : m);
    final next = json['nextProfileId'];
    s._nextId = next is int && next > maxId ? next : maxId + 1;

    Map<int, T> perProfile<T>(String key, T? Function(Object?) read) {
      final m = json[key];
      if (m == null) return {};
      if (m is! Map) throw FormatException('$key must be an object');
      return {
        for (final e in m.entries)
          if (int.tryParse('${e.key}') case final id? when s.profile(id) != null) id: ?read(e.value),
      };
    }

    s._stats.addAll(
      perProfile('stats', (v) {
        if (v is! Map) return null;
        return {for (final e in v.entries) ?_game(e.key): GameStats.fromJson(e.value)};
      }),
    );
    s._stickers.addAll(
      perProfile('stickers', (v) {
        if (v is! List) return null;
        return {
          for (final k in v)
            if (k is String && _parseSticker(k) != null) k,
        };
      }),
    );
    s._medals.addAll(
      perProfile('medals', (v) {
        if (v is! List) return null;
        return {for (final k in v) ?_game(k)};
      }),
    );
    final world = json['lastWorld'];
    s.lastWorld = WorldId.values.where((w) => w.id == world).firstOrNull;
    final unlock = json['unlock'];
    s.unlocked = unlock is Map && unlock['full'] == true;
    if (unlock is Map && unlock['packs'] is List) {
      s.packs.addAll([for (final p in unlock['packs'] as List) if (p is String) p]);
    }
    return s;
  }
}

GameId? _game(Object? id) => GameId.values.where((g) => g.id == id).firstOrNull;

Sticker? _parseSticker(String key) {
  final parts = key.split('@');
  if (parts.length != 2) return null;
  final g = _game(parts[0]);
  final w = WorldId.values.where((w) => w.id == parts[1]).firstOrNull;
  return g == null || w == null ? null : (game: g, world: w);
}
