import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_kulicky/tg_kulicky.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) {
  final pts = (v2['pts'] as Map).cast<String, Object?>();
  final shots = (v2['shots'] as Map).cast<String, Object?>();
  return {
    'round': v2['round'],
    'turn': _side(v2['turn']),
    'playerPts': pts['a'],
    'aiPts': pts['b'],
    'playerShot': shots['a'],
    'aiShot': shots['b'],
    'over': v2['over'],
    'rng': v2['rng'],
  };
}

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/kulicky.json through the adapter', () {
    final errors = checkGttVectors('kulicky', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(KulickyTable(), {...c, 'steps': steps});
      final r = got.result;
      final score = r == null ? null : (r['score'] as Map);
      return (
        states: [for (final s in got.states) toGttState(s)],
        result: r == null
            ? null
            : {
                'winner': _side(r['winner']),
                'stars': r['stars'],
                'score': score!['a'],
                'playerPts': score['a'],
                'aiPts': score['b'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/kulicky.json (contract v2)',
    () => expect(checkTableVectors(KulickyTable()), isEmpty),
    skip: !File('$repoRoot/vectors/kulicky.json').existsSync(),
  );
}
