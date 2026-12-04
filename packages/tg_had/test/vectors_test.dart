import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_had/tg_had.dart';

/// Replays a GTT v1 case with the v2 rules and `seats: 1` (specs/games/had.md): the player's turns are seat A's,
/// the player's ticks are clock ticks, the result is GTT's computed from the state (stars by `starScores`).
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final rules = HadTable();
  var s = rules.init({...cfg, 'seats': 1}, c['seed'] as int);
  Map<String, Object?> gtt() {
    final a = s.a.toJson()..remove('crash');
    return {
      ...a,
      'food': [s.food.$1, s.food.$2],
      'over': s.over,
      'rng': s.rng,
    };
  }

  final states = <Map<String, Object?>>[];
  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    final HadV2Action action;
    if (a['by'] == 'timeout') {
      action = const HadV2Action.timeout();
    } else if (a['op'] == 'turn') {
      action = HadV2Action.turn(Seat.a, a['dir'] as int);
    } else {
      action = HadV2Action.tick((a['n'] as int?) ?? 1);
    }
    s = rules.apply(s, action);
    states.add(gtt());
  }
  Map<String, Object?>? result;
  if (s.over) {
    final ss = (cfg['starScores'] as List).cast<int>();
    final score = s.a.score;
    final stars = score >= ss[0] ? 3 : (score >= ss[1] ? 2 : (score >= ss[2] ? 1 : 0));
    result = {'winner': stars >= 1 ? 'player' : 'ai', 'stars': stars, 'score': score, 'length': s.a.body.length};
  }
  return (states: states, result: result);
}

void main() {
  // One snake of the v2 rules must replay GTT's v1 games exactly (NAPROTI_PLAN 6.3).
  test('vectors/gtt/had.json through the two-snake rules', () => expect(checkGttVectors('had', replayAsGtt), isEmpty));

  test(
    'vectors/had.json (contract v2, spec v2)',
    () => expect(checkTableVectors(HadTable()), isEmpty),
    skip: !File('$repoRoot/vectors/had.json').existsSync(),
  );
}
