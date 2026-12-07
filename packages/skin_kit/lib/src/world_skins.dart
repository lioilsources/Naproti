import 'skin.dart';

/// Keeps the skin of one world at a time (NAPROTI_PLAN 12, M6-A4): opening another world disposes the previous
/// world's decoded sheets, so memory holds at most one world's `skin.cache_mb`.
class WorldSkins {
  WorldSkins(this._open);

  final Future<Skin> Function(String worldId) _open;
  String? _world;
  Skin? _skin;

  /// The world whose skin is open, or null.
  String? get world => _world;

  /// The skin of [worldId]; the previous world's skin is released first.
  Future<Skin> of(String worldId) async {
    final current = _skin;
    if (current != null && _world == worldId) return current;
    forget();
    final skin = await _open(worldId);
    _world = worldId;
    _skin = skin;
    return skin;
  }

  /// Releases the skin of [worldId] (a pack was installed or removed); without an argument, whatever is open.
  void forget([String? worldId]) {
    if (worldId != null && worldId != _world) return;
    _skin?.dispose();
    _skin = null;
    _world = null;
  }

  void dispose() => forget();
}
