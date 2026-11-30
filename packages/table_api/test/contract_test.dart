import 'dart:io';

import 'package:rules_core/rules_core.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:test/test.dart';

void main() {
  test('seat B keeps the GTT AI stream, seat A has its own', () {
    expect(seatAiPrng(42, Seat.b).state, aiPrng(42).state);
    expect(seatAiPrng(42, Seat.a).state, isNot(seatAiPrng(42, Seat.b).state));
    expect(seatAiPrng(42, Seat.a).state, (42 ^ 0x9E3779B9) & 0xFFFFFFFF);
  });

  test('seats map to JSON ids and back', () {
    expect(Seat.fromId('a'), Seat.a);
    expect(Seat.b.other, Seat.a);
    expect(() => Seat.fromId('player'), throwsFormatException);
  });

  test('AI steps are only {by, level}', () {
    expect(isAiStep({'by': 'a', 'level': 3}), isTrue);
    expect(
      isAiStep({
        'by': 'b',
        'level': 3,
        'path': [1],
      }),
      isFalse,
    );
    expect(isAiStep({'by': 'clock', 'op': 'tick', 'n': 1}), isFalse);
  });

  test('events serialise without empty fields', () {
    expect(const GameEvent(GameEventType.captured, seat: Seat.a, cells: [5]).toJson(), {
      'type': 'captured',
      'seat': 'a',
      'cells': [5],
    });
  });

  // vectors/prng.json (vendored with rules_core, whose own test reads GTT's parity.yaml).
  test('vectors/prng.json', () {
    final v = readVectors('$repoRoot/vectors/prng.json');
    for (final c in (v['cases'] as List).cast<Map<String, Object?>>()) {
      final states = replayers['prng']!(c);
      final steps = (c['steps'] as List).cast<Map<String, Object?>>();
      for (var i = 0; i < steps.length; i++) {
        expect(canonical(states[i]), canonical(steps[i]['state']), reason: '${c['name']} step $i');
      }
    }
  }, skip: !File('$repoRoot/vectors/prng.json').existsSync());
}
