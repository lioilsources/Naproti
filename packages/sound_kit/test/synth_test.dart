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
    expect(s.say('ovecky_t1'), isFalse);
    s.babble('robot', 7);
    await s.useWorld({'place': Uint8List(0)});
    await s.useBabble('maly', [Uint8List(0)]);
    s.useVoice({'ovecky_t1'}, (_) async => null);
    s.dispose();
  });

  test('every voice has twelve short syllables', () {
    expect(babbleVoices, containsAll(['maly', 'velky', 'pisklavy', 'brucoun', 'robot', 'bublavy']));
    for (final v in babbleVoices) {
      final lengths = {for (var i = 0; i < 12; i++) notesMs(placeholderSyllable(v, i))};
      expect(lengths.every((ms) => ms >= 60 && ms <= 500), isTrue, reason: v);
      expect(synthWav(placeholderSyllable(v, 3)), isNot(synthWav(placeholderSyllable(v, 4))), reason: v);
    }
    // Voices differ in pitch: the small voice is higher than the grumbler.
    expect(placeholderSyllable('pisklavy', 0)[1].hz, greaterThan(placeholderSyllable('brucoun', 0)[1].hz));
  });

  test('a babble sentence has 2–4 syllables decided by the seed alone', () {
    final sizes = <int>{};
    for (var seed = 0; seed < 200; seed++) {
      final plan = babblePlan(seed, min: 2, max: 4, count: 12);
      expect(plan, babblePlan(seed, min: 2, max: 4, count: 12));
      expect(plan.length, inInclusiveRange(2, 4));
      expect(plan.every((i) => i >= 0 && i < 12), isTrue);
      sizes.add(plan.length);
    }
    expect(sizes, {2, 3, 4});
    expect(keySeed('hintCapture'), keySeed('hintCapture'));
    expect(keySeed('hintCapture'), isNot(keySeed('hintBlock')));
  });

  test('speak plays the recording, else babbles in the guide voice', () {
    final s = _Recorder({'ovecky_t1'});
    expect(s.speak('ovecky_t1', 'velky'), isTrue);
    expect(s.speak('hintBlock', 'velky'), isFalse);
    expect(s.log, ['say ovecky_t1', 'babble velky ${keySeed('hintBlock')}']);
  });
}

class _Recorder extends TableSound {
  _Recorder(this.lines);

  final Set<String> lines;
  final log = <String>[];

  @override
  void play(String name) => log.add('play $name');

  @override
  bool say(String key) {
    if (!lines.contains(key)) return false;
    log.add('say $key');
    return true;
  }

  @override
  void babble(String voice, int seed) => log.add('babble $voice $seed');

  @override
  Future<void> useWorld(Map<String, Uint8List> sounds) async {}

  @override
  Future<void> useBabble(String voice, List<Uint8List> syllables) async {}

  @override
  void useVoice(Set<String>? keys, LineLoader? load) {}

  @override
  void dispose() {}
}
