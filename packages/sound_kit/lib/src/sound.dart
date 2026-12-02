import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:shared_gen/shared_gen.dart';

import 'synth.dart';

/// Loads one guide line (Ogg bytes) by its i18n key; null when missing.
typedef LineLoader = Future<Uint8List?> Function(String key);

/// Table sounds by name (`place`, `capture`, `roll`, `win`, `seesaw`, `flip`, `goal`), the guide's voice (8.5) and the
/// figures' babble (7.4). Never fails a game: an unknown name or a missing engine plays nothing.
abstract class TableSound {
  const TableSound();

  void play(String name);

  /// Plays the recorded guide line [key]; false when the language has no recording of it.
  bool say(String key);

  /// Babbles a short sentence in [voice]; [seed] picks the syllables (the same seed babbles the same way).
  void babble(String voice, int seed);

  /// The world pack's sounds (`audio.<name>`) replace the placeholders of the same name; others go back to them.
  Future<void> useWorld(Map<String, Uint8List> sounds);

  /// Recorded syllables of [voice] (pack-guides) replace its placeholder babble.
  Future<void> useBabble(String voice, List<Uint8List> syllables);

  /// The guide's recorded lines ([keys] loaded by [load]); null keys = no voice for the language.
  void useVoice(Set<String>? keys, LineLoader? load);

  void dispose();

  /// The guide speaks [key]: the recording when there is one, else babble in [voice]. True when recorded.
  bool speak(String key, String voice) {
    if (say(key)) return true;
    babble(voice, keySeed(key));
    return false;
  }
}

/// No sound (tests, muted).
class SilentSound extends TableSound {
  const SilentSound();

  @override
  void play(String name) {}

  @override
  bool say(String key) => false;

  @override
  void babble(String voice, int seed) {}

  @override
  Future<void> useWorld(Map<String, Uint8List> sounds) async {}

  @override
  Future<void> useBabble(String voice, List<Uint8List> syllables) async {}

  @override
  void useVoice(Set<String>? keys, LineLoader? load) {}

  @override
  void dispose() {}
}

/// Low-latency effects through flutter_soloud (NAPROTI_PLAN 12, OVĚŘ in docs/overeni.md).
class SoloudSound extends TableSound {
  SoloudSound._(this._soloud, this._t);

  /// Starts the engine and loads the placeholders; falls back to [SilentSound] when the engine is not there.
  static Future<TableSound> start(TuningSound tuning) async {
    try {
      final s = SoLoud.instance;
      if (!s.isInitialized) await s.init();
      final out = SoloudSound._(s, tuning);
      await out._loadPlaceholders();
      return out;
    } on Object catch (e) {
      debugPrint('sound: off ($e)');
      return const SilentSound();
    }
  }

  final SoLoud _soloud;
  final TuningSound _t;
  final Map<String, AudioSource> _sources = {};
  final Map<String, AudioSource> _placeholders = {};
  final Map<String, List<AudioSource>> _syllables = {};
  final Map<String, AudioSource> _lines = {};
  final List<Timer> _timers = [];
  Set<String>? _lineKeys;
  LineLoader? _loadLine;
  SoundHandle? _speaking;

  /// Lines kept decoded (the last few spoken).
  static const _lineCache = 6;

  Future<void> _loadPlaceholders() async {
    for (final e in placeholderSounds.entries) {
      _placeholders[e.key] = _sources[e.key] = await _soloud.loadMem('${e.key}.wav', synthWav(e.value));
    }
    for (final v in babbleVoices) {
      _syllables[v] = [
        for (var i = 0; i < 12; i++) await _soloud.loadMem('$v-$i.wav', synthWav(placeholderSyllable(v, i))),
      ];
    }
  }

  @override
  void play(String name) {
    final src = _sources[name];
    if (src == null) return;
    _soloud.play(src, volume: _t.volume);
  }

  @override
  bool say(String key) {
    final load = _loadLine;
    if (load == null || !(_lineKeys?.contains(key) ?? false)) return false;
    unawaited(_sayLater(key, load));
    return true;
  }

  Future<void> _sayLater(String key, LineLoader load) async {
    var src = _lines.remove(key);
    if (src == null) {
      final raw = await load(key);
      if (raw == null) return;
      src = await _soloud.loadMem('line-$key.ogg', raw);
    }
    _lines[key] = src; // most recent last
    while (_lines.length > _lineCache) {
      final oldest = _lines.keys.first;
      await _soloud.disposeSource(_lines.remove(oldest)!);
    }
    final old = _speaking;
    if (old != null && _soloud.getIsValidVoiceHandle(old)) await _soloud.stop(old);
    _speaking = _soloud.play(src, volume: _t.voiceVolume);
  }

  @override
  void babble(String voice, int seed) {
    final syl = _syllables[voice] ?? _syllables['maly'];
    if (syl == null || syl.isEmpty) return;
    var at = Duration.zero;
    for (final i in babblePlan(seed, min: _t.babbleMin, max: _t.babbleMax, count: syl.length)) {
      final src = syl[i];
      _timers.add(Timer(at, () => _soloud.play(src, volume: _t.volume)));
      at += _soloud.getLength(src) + Duration(milliseconds: _t.babbleGapMs);
    }
    _timers.removeWhere((t) => !t.isActive);
  }

  @override
  Future<void> useWorld(Map<String, Uint8List> sounds) async {
    for (final name in {..._sources.keys, ...sounds.keys}) {
      final old = _sources[name];
      final raw = sounds[name];
      if (raw != null) {
        _sources[name] = await _soloud.loadMem('world-$name.ogg', raw);
      } else if (_placeholders[name] != null) {
        _sources[name] = _placeholders[name]!;
      } else {
        _sources.remove(name);
      }
      if (old != null && old != _sources[name] && !_placeholders.containsValue(old)) await _soloud.disposeSource(old);
    }
  }

  @override
  Future<void> useBabble(String voice, List<Uint8List> syllables) async {
    if (syllables.isEmpty) return;
    final loaded = [
      for (var i = 0; i < syllables.length; i++) await _soloud.loadMem('$voice-pack-$i.ogg', syllables[i]),
    ];
    final old = _syllables[voice];
    _syllables[voice] = loaded;
    for (final s in old ?? const <AudioSource>[]) {
      await _soloud.disposeSource(s);
    }
  }

  @override
  void useVoice(Set<String>? keys, LineLoader? load) {
    _lineKeys = keys;
    _loadLine = load;
    for (final s in _lines.values) {
      unawaited(_soloud.disposeSource(s));
    }
    _lines.clear();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _soloud.deinit();
    _sources.clear();
  }
}
