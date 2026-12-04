import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_posuvne/tg_posuvne.dart';

/// Replays a GTT v1 case with the two-seat rules on a 4 × 4 board: seat A plays the GTT player's moves,
/// seat B never moves (specs/games/posuvne.md, "Převzetí").
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final moves = (cfg['shuffleMoves'] as List).cast<int>();
  final level = (cfg['level'] as int).clamp(1, moves.length);
  final rules = PosuvneTable();
  var s = rules.init({'size': 4, 'shuffle': moves[level - 1]}, c['seed'] as int);
  final states = <Map<String, Object?>>[];
  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    s = rules.apply(
      s,
      a['by'] == 'timeout' ? const PosuvneTableAction.timeout() : PosuvneTableAction(Seat.a, a['tile'] as int),
    );
    states.add({
      'tiles': s.tilesA,
      'moves': s.movesA,
      'par': s.par,
      'over': s.over,
      'solved': s.winner == Seat.a,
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
            'moves': r.movesA,
            'par': r.par,
          },
  );
}

void main() {
  // The race keeps GTT's shuffle and moves: GTT's single-player games replay on seat A (NAPROTI_PLAN 6.3).
  test(
    'vectors/gtt/posuvne.json through the two-seat rules',
    () => expect(checkGttVectors('posuvne', replayAsGtt), isEmpty),
  );

  test(
    'vectors/posuvne.json (contract v2, spec v2)',
    () => expect(checkTableVectors(PosuvneTable()), isEmpty),
    skip: !File('$repoRoot/vectors/posuvne.json').existsSync(),
  );
}
