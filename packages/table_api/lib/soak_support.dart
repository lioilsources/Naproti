/// Soak test support (plans/M2_DESKOVKY.md, M2-S15): many seeded games of mixed random and AI play through the
/// rules alone. Catches what vectors cannot: a seat with no legal action, an AI move outside the legal list, a game
/// that never ends, a crash in events or views.
library;

import 'table_api.dart';
import 'vector_test_support.dart';

/// The configs of every case in `vectors/<id>.json`; the soak plays each of them.
List<Map<String, Object?>> vectorConfigs(String id, {String root = repoRoot}) {
  final v = readVectors('$root/vectors/$id.json');
  final seen = <String>{};
  return [
    for (final c in (v['cases'] as List).cast<Map<String, Object?>>())
      if (seen.add(canonical(c['config'])) && c['config'] is Map) (c['config'] as Map).cast<String, Object?>(),
  ];
}

/// Plays [seeds] games per config; returns the problems found (empty = pass). Each ply the mover takes either a
/// random legal action or `aiAction` at a random level 1–5; the AI choice must be in `legalActions`.
/// Only turn-based games ([TurnModel.turns]) are soaked; others answer an empty list.
List<String> soakTable<S, A, R extends TableResult>(
  TableRules<S, A, R> rules, {
  required List<Map<String, Object?>> configs,
  int seeds = 20,
  int maxPlies = 3000,
}) {
  if (rules.turnModel != TurnModel.turns) return const [];
  final problems = <String>[];
  for (var ci = 0; ci < configs.length; ci++) {
    for (var seed = 1; seed <= seeds; seed++) {
      final where = '${rules.id} config $ci seed $seed';
      try {
        final p = _play(rules, configs[ci], seed, maxPlies);
        if (p != null) problems.add('$where: $p');
      } on Object catch (e) {
        problems.add('$where: threw $e');
      }
      if (problems.length >= 10) return problems;
    }
  }
  return problems;
}

String? _play<S, A, R extends TableResult>(TableRules<S, A, R> rules, Map<String, Object?> config, int seed, int max) {
  final ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  final pick = Prng(seed * 7919 + 17);
  var s = rules.init(config, seed);
  for (var ply = 0; ply < max; ply++) {
    if (rules.result(s) != null) return null;
    final seat = rules.toMove(s);
    if (seat == null) return 'ply $ply: no seat to move and no result';
    final legal = rules.legalActions(s, seat);
    if (legal.isEmpty) return 'ply $ply: ${seat.id} has no legal action';
    final A action;
    if (pick.nextInt(2) == 0) {
      action = legal[pick.nextInt(legal.length)];
    } else {
      action = rules.aiAction(s, seat, 1 + pick.nextInt(5), ai[seat]!);
      final json = canonical(rules.actionToJson(action));
      if (!legal.any((a) => canonical(rules.actionToJson(a)) == json)) {
        return 'ply $ply: AI chose $json, not a legal action';
      }
    }
    final next = rules.apply(s, action);
    rules.events(s, action, next);
    rules.stateToJson(next);
    for (final v in [Seat.a, Seat.b, null]) {
      rules.view(next, v);
    }
    s = next;
  }
  return rules.result(s) == null ? 'no result after $max plies' : null;
}
