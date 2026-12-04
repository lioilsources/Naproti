import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/desetitisic/tutorial.yaml over the contract v2 adapter (the vendored rules stay untouched).
/// setup `{phase, roll, dice, turnScore, rng, a, b}` (seat A to move); demo `{by, op}` (roll or bank) or
/// `{by, op: keep, values}`; expect `{by, op, values}` (any subset; `values` = the kept dice, ascending). Pure Dart.
class DesetitisicTutorial implements TutorialAdapter<DesetitisicV2State, DesetitisicV2Action> {
  DesetitisicTutorial(this.table);

  /// Started (`start`/`init`), so it knows its config.
  final DesetitisicTable table;

  @override
  DesetitisicV2State setup(Map<String, Object> setup) {
    final roll = (setup['roll'] as List?)?.cast<int>() ?? const <int>[];
    return DesetitisicV2State(
      DesetitisicState(
        player: setup['a'] as int? ?? 0,
        ai: setup['b'] as int? ?? 0,
        turn: 'player',
        phase: setup['phase'] as String? ?? 'roll',
        roll: List.unmodifiable(roll),
        dice: setup['dice'] as int? ?? 6,
        turnScore: setup['turnScore'] as int? ?? 0,
        round: 1,
        lastBust: false,
        over: false,
        rng: setup['rng'] as int? ?? 1,
      ),
    );
  }

  @override
  DesetitisicV2Action demo(Map<String, Object> demo, DesetitisicV2State s) {
    final by = Seat.fromId(demo['by'] as String? ?? 'a');
    return switch (demo['op']) {
      'bank' => DesetitisicV2Action.bank(by),
      'keep' => DesetitisicV2Action.keep(by, _indices(s.roll, (demo['values'] as List).cast<int>())),
      _ => DesetitisicV2Action.roll(by),
    };
  }

  /// Indices of [values] in [roll], first matches, ascending.
  static List<int> _indices(List<int> roll, List<int> values) {
    final used = <int>{};
    for (final v in values) {
      for (var i = 0; i < roll.length; i++) {
        if (roll[i] == v && used.add(i)) break;
      }
    }
    return List.unmodifiable(used.toList()..sort());
  }

  @override
  bool matches(Map<String, Object> expect, DesetitisicV2Action action, DesetitisicV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op) return false;
    final values = (expect['values'] as List?)?.cast<int>();
    if (values != null) {
      if (!action.isKeep) return false;
      final kept = [for (final i in action.dice) s.roll[i]]..sort();
      if (kept.join(',') != ([...values]..sort()).join(',')) return false;
    }
    return true;
  }

  @override
  List<DesetitisicV2Action> legal(DesetitisicV2State s) => s.over ? const [] : table.legalActions(s, s.turn);

  @override
  DesetitisicV2State apply(DesetitisicV2State s, DesetitisicV2Action action) => table.apply(s, action);
}
