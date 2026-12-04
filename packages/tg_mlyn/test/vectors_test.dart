import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_mlyn/tg_mlyn.dart';

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) => {
  ...v2,
  'board': boardToGtt(v2['board'] as String),
  'hand': {'player': (v2['hand'] as Map)['a'], 'ai': (v2['hand'] as Map)['b']},
  'turn': v2['turn'] == 'a' ? 'player' : 'ai',
  'winner': switch (v2['winner']) {
    'a' => 'player',
    'b' => 'ai',
    final w => w,
  },
};

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/mlyn.json through the adapter', () {
    final errors = checkGttVectors('mlyn', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(MlynTable(), {...c, 'steps': steps});
      final r = got.result;
      return (
        states: [for (final s in got.states) toGttState(s)],
        result: r == null
            ? null
            : {
                'winner': switch (r['winner']) {
                  'a' => 'player',
                  'b' => 'ai',
                  final w => w,
                },
                'stars': r['stars'],
                'score': (r['score'] as Map)['a'],
                'byPieces': r['byPieces'],
                'plies': r['plies'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/mlyn.json (contract v2)',
    () => expect(checkTableVectors(MlynTable()), isEmpty),
    skip: !File('$repoRoot/vectors/mlyn.json').existsSync(),
  );
}
