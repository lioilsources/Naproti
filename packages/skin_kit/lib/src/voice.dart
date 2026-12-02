import 'dart:convert';
import 'dart:typed_data';

import 'source.dart';

/// The guide's voice in one language (`pack-voice-<lang>-<ver>`, specs/pack.md, NAPROTI_PLAN 8.5): one Ogg per
/// i18n key. Lines are read when spoken, not up front (about 900 per language).
class VoicePack {
  VoicePack._(this.lang, this.lines, this._source);

  /// Opens voice.json in [source]; null when the language has no voice (the guide then babbles).
  static Future<VoicePack?> open(PackSource source) async {
    final raw = await source.bytes('voice.json');
    if (raw == null) return null;
    try {
      final j = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      final lines = {for (final e in (j['lines'] as Map<String, dynamic>).entries) e.key: e.value as String};
      return VoicePack._(j['lang'] as String, lines, source);
    } on Object {
      return null;
    }
  }

  final String lang;

  /// i18n key → path in the pack.
  final Map<String, String> lines;
  final PackSource _source;

  bool has(String key) => lines.containsKey(key);

  /// The Ogg bytes of [key], or null.
  Future<Uint8List?> line(String key) async {
    final path = lines[key];
    return path == null ? null : _source.bytes(path);
  }
}
