import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) => {
  'player': v2['a'],
  'ai': v2['b'],
  'turn': _side(v2['turn']),
  'phase': v2['phase'],
  'roll': v2['roll'],
  'dice': v2['dice'],
  'turnScore': v2['turnScore'],
  'round': v2['round'],
  'lastBust': v2['lastBust'],
  'over': v2['over'],
  'rng': v2['rng'],
};

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/desetitisic.json through the adapter', () {
    final errors = checkGttVectors('desetitisic', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(DesetitisicTable(), {...c, 'steps': steps});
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
                'player': score['a'],
                'ai': score['b'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/desetitisic.json (contract v2)',
    () => expect(checkTableVectors(DesetitisicTable()), isEmpty),
    skip: !File('$repoRoot/vectors/desetitisic.json').existsSync(),
  );
}
