import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_hokej/tg_hokej.dart';

/// Replays a GTT v2 case with the v3 rules: seat A plays the GTT player's actions, seat B is GTT's automaton
/// re-targeted through `aiAction` every `aiReact` unpaused ticks at speed `aiSpeed` (specs/games/hokej.md, AI).
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final level = cfg['level'] as int;
  final react = (cfg['aiReact'] as List).cast<int>()[level - 1];
  final rules = HokejTable();
  var s = rules.init({
    ...cfg,
    'speedA': cfg['malletSpeed'],
    'speedB': (cfg['aiSpeed'] as List).cast<int>()[level - 1],
  }, c['seed'] as int);
  var aiClock = 0;
  final states = <Map<String, Object?>>[];
  Map<String, Object?> gtt() {
    final j = s.toJson();
    return {
      'tick': j['tick'],
      'puck': j['puck'],
      'me': j['a'],
      'ai': j['b'],
      'playerGoals': s.goalsA,
      'aiGoals': s.goalsB,
      'pause': j['pause'],
      'aiClock': aiClock,
      'over': j['over'],
    };
  }

  for (final step in (c['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    if (a['by'] == 'timeout') {
      s = rules.apply(s, const HokejV2Action.timeout());
    } else if (a['op'] == 'move') {
      s = rules.apply(s, HokejV2Action.move(Seat.a, a['x'] as int, a['y'] as int));
    } else {
      for (var k = 0; k < (a['n'] as int) && !s.over; k++) {
        if (s.pause == 0) {
          aiClock += 1;
          if (aiClock >= react) {
            aiClock = 0;
            s = rules.apply(s, rules.aiAction(s, Seat.b, level, Prng(1)));
          }
        }
        final goals = s.goalsA + s.goalsB;
        s = rules.apply(s, const HokejV2Action.tick(1));
        if (s.goalsA + s.goalsB != goals) aiClock = 0;
      }
    }
    states.add(gtt());
  }
  final r = rules.result(s);
  return (
    states: states,
    result: r == null
        ? null
        : {
            'winner': switch (r.winner) {
              Seat.a => 'player',
              Seat.b => 'ai',
              null => 'draw',
            },
            'stars': r.stars,
            'score': r.scoreA,
            'playerGoals': r.scoreA,
            'aiGoals': r.scoreB,
          },
  );
}

void main() {
  // The v3 tick with the automaton moved out must replay GTT's v2 games exactly (NAPROTI_PLAN 6.3 bod 2).
  test(
    'vectors/gtt/hokej.json through the two-seat rules',
    () => expect(checkGttVectors('hokej', replayAsGtt), isEmpty),
  );

  test(
    'vectors/hokej.json (contract v2, spec v3)',
    () => expect(checkTableVectors(HokejTable()), isEmpty),
    skip: !File('$repoRoot/vectors/hokej.json').existsSync(),
  );
}
