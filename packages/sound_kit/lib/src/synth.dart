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

/// Placeholder babble (7.4) until pack-guides brings `babble/<voice>/NN.ogg`: per voice 12 syllables, each a short
/// consonant burst and a vowel glide around the voice's pitch. Voices: maly, velky, pisklavy, brucoun, robot, bublavy.
const _voicePitch = <String, (double hz, Wave wave, double wobble)>{
  'maly': (420, Wave.sine, 60),
  'velky': (190, Wave.sine, 30),
  'pisklavy': (760, Wave.sine, 120),
  'brucoun': (120, Wave.square, 15),
  'robot': (300, Wave.square, 0),
  'bublavy': (340, Wave.sine, 220),
};

/// The voices placeholder babble knows.
List<String> get babbleVoices => _voicePitch.keys.toList();

/// Syllable [i] (0–11) of [voice] as notes; an unknown voice speaks like `maly`.
List<Note> placeholderSyllable(String voice, int i) {
  final (hz, wave, wobble) = _voicePitch[voice] ?? _voicePitch['maly']!;
  // Twelve vowels: pitch steps of a pentatonic-ish ladder, alternating rising and falling glides.
  const steps = [1.0, 1.12, 0.9, 1.25, 0.84, 1.33, 1.06, 0.95, 1.18, 0.8, 1.4, 1.0];
  final f = hz * steps[i % steps.length];
  final glide = (i.isEven ? 1 : -1) * (wobble + f * 0.08);
  final gain = wave == Wave.square ? 0.18 : 0.45;
  return [
    Note(0, 18 + (i % 3) * 6, wave: Wave.noise, decay: 80, gain: 0.12),
    Note(f, 90 + (i % 4) * 20, wave: wave, decay: 9, gain: gain, slide: glide),
  ];
}

/// Length of [notes] in ms.
double notesMs(List<Note> notes) => notes.fold(0.0, (s, n) => s + n.ms);

/// Which syllables a babble sentence uses (7.4): [min]–[max] of [count] syllables, decided by [seed] alone.
List<int> babblePlan(int seed, {required int min, required int max, required int count}) {
  var x = (seed & 0x7FFFFFFF) ^ 0x2545F491;
  int next() {
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    return x & 0x7FFFFFFF;
  }

  final n = min + next() % (max - min + 1);
  return [for (var i = 0; i < n; i++) next() % count];
}

/// A stable seed for a text key (FNV-1a), so a line always babbles the same way.
int keySeed(String key) {
  var h = 0x811C9DC5;
  for (final c in key.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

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
