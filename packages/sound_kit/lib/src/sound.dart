
import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'synth.dart';

/// Table sounds by name (`place`, `capture`, `roll`, `win`, `seesaw`, `flip`, `goal`). Never fails a game:
/// an unknown name or a missing engine plays nothing.
abstract class TableSound {
  void play(String name);

  /// Replaces a placeholder with the world pack's sound (`audio/<name>.ogg`).
  Future<void> use(String name, Uint8List bytes);
  void dispose();
}

/// No sound (tests, muted).
class SilentSound implements TableSound {
  const SilentSound();

  @override
  void play(String name) {}

  @override
  Future<void> use(String name, Uint8List bytes) async {}

  @override
  void dispose() {}
}

/// Low-latency effects through flutter_soloud (NAPROTI_PLAN 12, OVĚŘ in docs/overeni.md).
class SoloudSound implements TableSound {
  SoloudSound._(this._soloud, this.volume);

  /// Starts the engine and loads the placeholders; falls back to [SilentSound] when the engine is not there.
  static Future<TableSound> start({double volume = 0.8}) async {
    try {
      final s = SoLoud.instance;
      if (!s.isInitialized) await s.init();
      final out = SoloudSound._(s, volume);
      for (final e in placeholderSounds.entries) {
        out._sources[e.key] = await s.loadMem('${e.key}.wav', synthWav(e.value));
      }
      return out;
    } on Object catch (e) {
      debugPrint('sound: off ($e)');
      return const SilentSound();
    }
  }

  final SoLoud _soloud;
  final double volume;
  final Map<String, AudioSource> _sources = {};

  @override
  void play(String name) {
    final src = _sources[name];
    if (src == null) return;
    _soloud.play(src, volume: volume);
  }

  @override
  Future<void> use(String name, Uint8List bytes) async {
    final old = _sources[name];
    _sources[name] = await _soloud.loadMem('$name.ogg', bytes);
    if (old != null) await _soloud.disposeSource(old);
  }

  @override
  void dispose() {
    _soloud.deinit();
    _sources.clear();
  }
}
