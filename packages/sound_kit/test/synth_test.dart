import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sound_kit/sound_kit.dart';

void main() {
  test('every placeholder is a valid, short, mono 16-bit WAV', () {
    for (final e in placeholderSounds.entries) {
      final wav = synthWav(e.value);
      final d = ByteData.sublistView(wav);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF', reason: e.key);
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE', reason: e.key);
      expect(d.getUint16(22, Endian.little), 1, reason: '${e.key} mono');
      expect(d.getUint16(34, Endian.little), 16, reason: '${e.key} 16 bit');
      final seconds = d.getUint32(40, Endian.little) / 2 / d.getUint32(24, Endian.little);
      expect(seconds, inExclusiveRange(0.02, 0.8), reason: e.key);
      expect(d.getUint32(4, Endian.little), wav.length - 8, reason: e.key);
    }
  });

  test('synthesis is deterministic and does not clip silently', () {
    final a = synthWav(placeholderSounds['roll']!);
    expect(synthWav(placeholderSounds['roll']!), a);
    final d = ByteData.sublistView(a);
    var peak = 0;
    for (var i = 44; i < a.length; i += 2) {
      peak = peak < d.getInt16(i, Endian.little).abs() ? d.getInt16(i, Endian.little).abs() : peak;
    }
    expect(peak, inExclusiveRange(1000, 32767));
  });

  test('the silent sound accepts everything', () async {
    const s = SilentSound();
    s.play('place');
    s.play('nonsense');
    await s.use('place', Uint8List(0));
    s.dispose();
  });
}
