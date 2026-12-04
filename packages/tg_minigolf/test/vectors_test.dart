import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_minigolf/tg_minigolf.dart';

/// Replays a GTT v1 case with the v2 rules: one player (seat A) with GTT's scatter of the case's level.
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final level = cfg['level'] as int;
  final g = defaultTuning.games.minigolf;
  final rules = MinigolfTable();
  var s = rules.init({
    ...cfg,
    'scatterA': (cfg['scatter'] as List).cast<int>()[level - 1],
    'scatterB': 0,
    'players': 1,
    'aiBudget': g.aiBudget,
    'aiCupOffsets': g.aiCupOffsets,
    'aiSides': g.aiSides,
    'aiPowers': g.aiPowers,
    'aiPick': g.aiPick,
  }, c['seed'] as int);
  final states = <Map<String, Object?>>[];
  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    s = rules.apply(s, rules.actionFromJson({...a, 'by': a['by'] == 'player' ? 'a' : a['by']}));
    states.add({
      'hole': s.hole,
      'strokes': s.a.strokes,
      'scores': s.a.scores,
      'x': s.a.x,
      'y': s.a.y,
      'over': s.over,
      'rng': s.rng,
    });
  }
  final r = rules.result(s);
  return (
    states: states,
    result: r == null
        ? null
        : {
            'winner': r.winner == Seat.a ? 'player' : 'ai',
            'stars': r.stars,
            'score': r.scoreA,
            'scores': s.a.scores,
            'par': r.par,
          },
  );
}

void main() {
  // NAPROTI_PLAN 6.3: the vendored GTT games replay through the two-seat rules with one player.
  test(
    'vectors/gtt/minigolf.json through the adapter',
    () => expect(checkGttVectors('minigolf', replayAsGtt), isEmpty),
  );

  test(
    'vectors/minigolf.json (contract v2)',
    () => expect(checkTableVectors(MinigolfTable()), isEmpty),
    skip: !File('$repoRoot/vectors/minigolf.json').existsSync(),
  );
}
