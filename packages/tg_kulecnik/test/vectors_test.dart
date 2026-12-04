import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_kulecnik/tg_kulecnik.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) {
  final last = (v2['last'] as Map).cast<String, Object?>();
  return {
    'balls': v2['balls'],
    'turn': _side(v2['turn']),
    'playerGroup': (v2['groups'] as Map)['a'],
    'shots': v2['shots'],
    'last': {...last, 'by': _side(last['by'])},
    'winner': _side(v2['winner']),
    'over': v2['over'],
  };
}

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/kulecnik.json through the adapter', () {
    final errors = checkGttVectors('kulecnik', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final config = {
        ...(c['config'] as Map).cast<String, Object?>(),
        'sampleAimR': 40000,
        'samplePowers': [35, 70, 100],
      };
      final got = replayTable(KulecnikTable(), {...c, 'config': config, 'steps': steps});
      final r = got.result;
      return (
        states: [for (final st in got.states) toGttState(st)],
        result: r == null
            ? null
            : {
                'winner': _side(r['winner']),
                'stars': r['stars'],
                'score': (r['score'] as Map)['a'],
                'playerLeft': (r['left'] as Map)['a'],
                'aiLeft': (r['left'] as Map)['b'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/kulecnik.json (contract v2)',
    () => expect(checkTableVectors(KulecnikTable()), isEmpty),
    skip: !File('$repoRoot/vectors/kulecnik.json').existsSync(),
  );
}
