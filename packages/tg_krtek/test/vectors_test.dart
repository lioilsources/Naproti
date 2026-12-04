import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_krtek/tg_krtek.dart';

/// Replays a GTT v1 case with the v2 rules: seat B whacks exactly what seat A whacks, so both halves stay equal and
/// the shared pop-ups are GTT's (specs/games/krtek.md, "Převzetí"). The GTT state is seat A's half.
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final rules = KrtekTable();
  var s = rules.init({
    ...cfg,
    'aiMissPct': [0, 0, 0, 0, 0],
  }, c['seed'] as int);
  final states = <Map<String, Object?>>[];
  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    if (a['by'] == 'timeout') {
      s = rules.apply(s, const KrtekV2Action.timeout());
    } else if (a['op'] == 'hit') {
      s = rules.apply(s, KrtekV2Action.hit(Seat.a, a['hole'] as int));
      s = rules.apply(s, KrtekV2Action.hit(Seat.b, a['hole'] as int));
    } else {
      s = rules.apply(s, KrtekV2Action.tick(a['n'] as int));
    }
    final j = s.toJson();
    states.add({
      'tick': j['tick'],
      'holes': (j['holes'] as Map)['a'],
      'nextSpawn': j['nextSpawn'],
      'score': s.scoreA,
      'hits': s.hitsA,
      'misses': s.missesA,
      'over': j['over'],
      'rng': j['rng'],
    });
  }
  final r = rules.result(s);
  return (
    states: states,
    result: r == null
        ? null
        : {
            'winner': r.stars >= 1 ? 'player' : 'ai',
            'stars': r.stars,
            'score': r.scoreA,
            'hits': r.hits.a,
            'misses': r.misses.a,
          },
  );
}

void main() {
  // With both seats whacking alike the v2 tick must replay GTT's games exactly (NAPROTI_PLAN 6.3 bod 2).
  test(
    'vectors/gtt/krtek.json through the two-seat rules',
    () => expect(checkGttVectors('krtek', replayAsGtt), isEmpty),
  );

  test(
    'vectors/krtek.json (contract v2, spec v2)',
    () => expect(checkTableVectors(KrtekTable()), isEmpty),
    skip: !File('$repoRoot/vectors/krtek.json').existsSync(),
  );
}
