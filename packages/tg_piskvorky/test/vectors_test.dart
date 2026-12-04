import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_piskvorky/tg_piskvorky.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT JSON of a v3 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) => {
  ...v2,
  'board': boardToGtt(v2['board'] as String),
  'turn': _side(v2['turn']),
  'winner': _side(v2['winner']),
};

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/piskvorky.json through the adapter', () {
    final errors = checkGttVectors('piskvorky', (c) {
      final steps = [
        for (final s in (c['steps'] as List).cast<Map<String, Object?>>())
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(PiskvorkyTable(), {...c, 'steps': steps});
      final r = got.result;
      return (
        states: [for (final s in got.states) toGttState(s)],
        result: r == null
            ? null
            : {
                'winner': _side(r['winner']),
                'stars': r['stars'],
                'score': (r['score'] as Map)['a'],
                'moves': r['moves'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test(
    'vectors/piskvorky.json (contract v2)',
    () => expect(checkTableVectors(PiskvorkyTable()), isEmpty),
    skip: !File('$repoRoot/vectors/piskvorky.json').existsSync(),
  );
}
