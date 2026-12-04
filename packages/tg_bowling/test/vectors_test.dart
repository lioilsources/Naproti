import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_bowling/tg_bowling.dart';

/// Replays a GTT v1 case (one player, ten frames) with the two-seat rules: seat A rolls GTT's actions on a
/// `frames: 10` game, seat B throws gutter balls whenever its turn comes. A's lane must match GTT's state
/// step by step; GTT's result is A's score, rolls and stars, GTT's winner `player` at ≥ 1 star.
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final t = BowlingTable();
  var s = t.init({
    ...cfg,
    'levelA': cfg['level'],
    'levelB': 1,
    'frames': 10,
    'aiTries': [1, 1, 1, 1, 1],
    'aiPowers': [50],
  }, c['seed'] as int);
  final states = <Map<String, Object?>>[];
  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    s = t.apply(
      s,
      a['by'] == 'timeout'
          ? const BowlingV2Action.timeout()
          : BowlingV2Action.roll(Seat.a, a['x'] as int, a['aim'] as int, a['power'] as int),
    );
    states.add({...s.a.toJson(), 'over': s.a.over || s.over});
    while (!s.over && s.turn == Seat.b) {
      s = t.apply(s, BowlingV2Action.roll(Seat.b, s.config.b.ballR, -2000000, 100));
    }
  }
  final r = t.result(s);
  return (
    states: states,
    result: r == null
        ? null
        : {'winner': r.stars >= 1 ? 'player' : 'ai', 'stars': r.stars, 'score': r.scoreA, 'rolls': r.rollsA},
  );
}

void main() {
  // NAPROTI_PLAN 6.3: the vendored GTT vectors replay through the two-seat rules.
  test(
    'vectors/gtt/bowling.json through the two-seat rules',
    () => expect(checkGttVectors('bowling', replayAsGtt), isEmpty),
  );

  test(
    'vectors/bowling.json (contract v2, spec v2)',
    () => expect(checkTableVectors(BowlingTable()), isEmpty),
    skip: !File('$repoRoot/vectors/bowling.json').existsSync(),
  );
}
