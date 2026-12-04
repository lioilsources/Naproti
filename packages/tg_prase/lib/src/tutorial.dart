import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/prase/tutorial.yaml (specs/games/prase.md "Průvodce") through the contract v2 adapter (the
/// vendored rules stay untouched): setup `{turn, a, b, turnScore, die, seed}` (banked points, the turn's gain, the
/// die on the tray; `seed` decides the next rolls, chosen so the lesson shows what it says); demo and expect
/// `{by, op: roll|hold}`. The player is seat A. Pure Dart.
class PraseTutorial implements TutorialAdapter<PraseV2State, PraseV2Action> {
  PraseTutorial(this.table);

  /// Started by the game (its config is the one the tutorial plays with).
  final PraseTable table;

  @override
  PraseV2State setup(Map<String, Object> setup) => PraseV2State(
    PraseState(
      player: setup['a'] as int? ?? 0,
      ai: setup['b'] as int? ?? 0,
      turn: setup['turn'] == 'b' ? 'ai' : 'player',
      turnScore: setup['turnScore'] as int? ?? 0,
      die: setup['die'] as int? ?? 0,
      bust: false,
      round: 1,
      over: false,
      rng: Prng(setup['seed'] as int? ?? 1).state,
    ),
  );

  PraseV2Action _action(Map<String, Object> m) {
    final by = Seat.fromId(m['by'] as String);
    return m['op'] == 'hold' ? PraseV2Action.hold(by) : PraseV2Action.roll(by);
  }

  @override
  PraseV2Action demo(Map<String, Object> demo, PraseV2State s) => _action(demo);

  @override
  bool matches(Map<String, Object> expect, PraseV2Action action, PraseV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op) return false;
    return true;
  }

  @override
  List<PraseV2Action> legal(PraseV2State s) => table.legalActions(s, s.turn);

  @override
  PraseV2State apply(PraseV2State s, PraseV2Action action) => table.apply(s, action);
}
