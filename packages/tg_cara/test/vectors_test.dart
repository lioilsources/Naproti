import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_cara/tg_cara.dart';

/// Replays a GTT case through the contract v2 adapter: seat A throws GTT's player aims, seat B is GTT's AI.
/// GTT picks the scatter by the level in each action; v2 keeps one scatter per seat in the config (the level of a
/// GTT case never changes), so `scatterA = scatter[level − 1]`, `scatterB = aiScatter[level − 1]`.
({List<Map<String, Object?>> states, Map<String, Object?>? result}) replayAsGtt(Map<String, Object?> c) {
  final cfg = (c['config'] as Map).cast<String, Object?>();
  final steps = (c['steps'] as List).cast<Map<String, Object?>>();
  final actions = [for (final s in steps) (s['action'] as Map).cast<String, Object?>()];
  final level = actions.firstWhere((a) => a['by'] != 'timeout')['level'] as int;
  final seed = c['seed'] as int;
  final t = CaraTable();
  var s = t.init({
    ...cfg,
    'scatterA': (cfg['scatter'] as List)[level - 1],
    'scatterB': (cfg['aiScatter'] as List)[level - 1],
    'aimMin': -1000,
    'aimMax': 1000,
  }, seed);
  final ai = seatAiPrng(seed, Seat.b);
  final states = <Map<String, Object?>>[];
  for (final a in actions) {
    expect(a['by'] == 'timeout' || a['level'] == level, isTrue, reason: 'one level per GTT case');
    final action = switch (a['by']) {
      'timeout' => const CaraV2Action.timeout(),
      'player' => CaraV2Action(Seat.a, a['y'] as int),
      _ => t.aiAction(s, Seat.b, level, ai),
    };
    s = t.apply(s, action);
    states.add(s.inner.toJson());
  }
  final r = t.result(s);
  return (states: states, result: r?.inner.toJson());
}

void main() {
  // NAPROTI_PLAN 6.3: vendored GTT vectors replay through the contract v2 adapter.
  test('vectors/gtt/cara.json through the adapter', () => expect(checkGttVectors('cara', replayAsGtt), isEmpty));

  test(
    'vectors/cara.json (contract v2)',
    () => expect(checkTableVectors(CaraTable()), isEmpty),
    skip: !File('$repoRoot/vectors/cara.json').existsSync(),
  );
}
