import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_sirky/tg_sirky.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) => {
  'left': v2['left'],
  'turn': _side(v2['turn']),
  'starter': _side(v2['starter']),
  'round': v2['round'],
  'player': v2['a'],
  'ai': v2['b'],
  'over': v2['over'],
  'rng': v2['rng'],
};

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/sirky.json through the adapter', () {
    final errors = checkGttVectors('sirky', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(SirkyTable(), {...c, 'steps': steps});
      final r = got.result;
      final score = r == null ? null : (r['score'] as Map);
      return (
        states: [for (final s in got.states) toGttState(s)],
        result: r == null
            ? null
            : {
                // v2 calls a tie a draw; GTT gave it to `ai`.
                'winner': r['winner'] == 'draw' ? 'ai' : _side(r['winner']),
                'stars': r['stars'],
                'score': 100 * (score!['a'] as int),
                'player': score['a'],
                'ai': score['b'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/sirky.json (contract v2)',
    () => expect(checkTableVectors(SirkyTable()), isEmpty),
    skip: !File('$repoRoot/vectors/sirky.json').existsSync(),
  );
}
