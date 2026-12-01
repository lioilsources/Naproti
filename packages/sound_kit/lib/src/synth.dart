import 'dart:math' as math;
import 'dart:typed_data';

/// Placeholder sounds made by code (like L0 figures) until a world pack brings `audio/<name>.ogg` (9.2).
/// Each is a few notes: frequency (Hz, 0 = noise), length (ms), waveform and how fast it fades.
enum Wave { sine, square, noise }

class Note {
  const Note(this.hz, this.ms, {this.wave = Wave.sine, this.decay = 8, this.gain = 0.6, this.slide = 0});

  final double hz, ms, decay, gain;

  /// Pitch change over the note (Hz).
  final double slide;
  final Wave wave;
}

/// The base set of table sounds (NAPROTI_PLAN 9.2 audio: položení, braní, hod, výhra, houpačka) and a few UI ones.
const placeholderSounds = <String, List<Note>>{
  'place': [Note(320, 70, decay: 30, gain: 0.5), Note(0, 30, wave: Wave.noise, decay: 60, gain: 0.15)],
  'capture': [Note(520, 80, wave: Wave.square, decay: 12, gain: 0.25), Note(780, 120, decay: 10)],
  'roll': [
    Note(0, 60, wave: Wave.noise, decay: 25, gain: 0.35),
    Note(0, 50, wave: Wave.noise, decay: 25, gain: 0.3),
    Note(0, 70, wave: Wave.noise, decay: 25, gain: 0.25),
    Note(260, 60, decay: 30, gain: 0.4),
  ],
  'win': [Note(523, 120), Note(659, 120), Note(784, 120), Note(1047, 260, decay: 4)],
  'seesaw': [Note(140, 260, wave: Wave.square, decay: 5, gain: 0.12, slide: 40)],
  'flip': [Note(900, 35, decay: 40, gain: 0.35)],
  'goal': [Note(440, 120, wave: Wave.square, decay: 6, gain: 0.25), Note(660, 220, decay: 5)],
};

/// 16-bit mono PCM WAV of [notes] at [rate] Hz. Deterministic (the noise has a fixed seed).
Uint8List synthWav(List<Note> notes, {int rate = 22050}) {
  final samples = <int>[];
  var seed = 0x2545F491;
  for (final n in notes) {
    final count = (n.ms * rate / 1000).round();
    var phase = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / rate;
      final hz = n.hz + n.slide * i / count;
      phase += 2 * math.pi * hz / rate;
      double v;
      switch (n.wave) {
        case Wave.sine:
          v = math.sin(phase);
        case Wave.square:
          v = math.sin(phase) >= 0 ? 1 : -1;
        case Wave.noise:
          seed ^= (seed << 13) & 0xFFFFFFFF;
          seed ^= seed >> 17;
          seed ^= (seed << 5) & 0xFFFFFFFF;
          v = (seed & 0xFFFF) / 0x7FFF - 1;
      }
      // Short attack, exponential decay.
      final env = math.min(1.0, i / (rate * 0.004)) * math.exp(-n.decay * t);
      samples.add((v * env * n.gain * 32767).round().clamp(-32768, 32767));
    }
  }
  final data = ByteData(44 + samples.length * 2);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}
