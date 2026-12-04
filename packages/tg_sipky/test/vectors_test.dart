import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_sipky/tg_sipky.dart';

String _side(Object? seat) => switch (seat) {
  'a' => 'player',
  'b' => 'ai',
  final w => '$w',
};

/// GTT's config of a case as v2: the player's scatter for A, the case's AI level picks B's scatter.
Map<String, Object?> v2Config(Map<String, Object?> c, List<Map<String, Object?>> steps) {
  final ai = steps.map((s) => s['action'] as Map).where((a) => a['by'] == 'ai');
  final level = ai.isEmpty ? 1 : ai.first['level'] as int;
  return {
    'start': c['start'],
    'maxRounds': c['maxRounds'],
    'scatterA': c['playerScatter'],
    'scatterB': (c['aiScatter'] as List)[level - 1],
    'starDarts': c['starDarts'],
  };
}

/// GTT JSON of a v2 state: the adapter must give back exactly what GTT recorded.
Map<String, Object?> toGttState(Map<String, Object?> v2) => {
  'player': v2['a'],
  'ai': v2['b'],
  'turn': _side(v2['turn']),
  'dart': v2['dart'],
  'turnStart': v2['turnStart'],
  'playerDarts': (v2['darts'] as Map)['a'],
  'round': v2['round'],
  'lastHit': v2['lastHit'],
  'over': v2['over'],
  'rng': v2['rng'],
};

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter, seat B = GTT's AI.
  test('vectors/gtt/sipky.json through the adapter', () {
    final errors = checkGttVectors('sipky', (c) {
      final steps = (c['steps'] as List).cast<Map<String, Object?>>();
      final mapped = [
        for (final s in steps)
          {
            'action': {
              for (final e in (s['action'] as Map).cast<String, Object?>().entries)
                e.key: e.key == 'by' ? const {'player': 'a', 'ai': 'b'}[e.value] ?? e.value : e.value,
            },
          },
      ];
      final got = replayTable(SipkyTable(), {
        ...c,
        'config': v2Config((c['config'] as Map).cast(), steps),
        'steps': mapped,
      });
      final r = got.result;
      return (
        states: [for (final s in got.states) toGttState(s)],
        result: r == null
            ? null
            : {
                'winner': _side(r['winner']),
                'stars': r['stars'],
                'score': (r['score'] as Map)['a'],
                'player': (r['left'] as Map)['a'],
                'ai': (r['left'] as Map)['b'],
                'playerDarts': (r['darts'] as Map)['a'],
              },
      );
    });
    expect(errors, isEmpty);
  });

  test('vectors/sipky.json (contract v2)', () => expect(checkTableVectors(SipkyTable()), isEmpty));
}
