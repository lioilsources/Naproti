import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/clovece/tutorial.yaml: setup `{a, b, roll, turn}` (`a`/`b` progress of each figure as in the
/// config `start`: −1 home, 0–39 track, 40–43 goal; `roll` is the number already thrown, so the step is in phase
/// `move` and deterministic), demo `{by, piece}`, expect `{by, piece}` (any subset). Pure Dart.
class CloveceTutorial implements TutorialAdapter<CloveceState, CloveceAction> {
  CloveceTutorial(this.rules, this.config);

  final CloveceRules rules;
  final CloveceConfig config;

  @override
  CloveceState setup(Map<String, Object> setup) {
    List<int> of(String k) =>
        List.unmodifiable((setup[k] as List?)?.cast<int>() ?? List.filled(config.figures, -1));
    final roll = setup['roll'] as int;
    return CloveceState(
      config: config,
      a: of('a'),
      b: of('b'),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      moving: true,
      roll: roll,
      sixes: roll == 6 ? 1 : 0,
      tries: 0,
      plies: 0,
      over: false,
      winner: null,
      rng: Prng(1).state,
    );
  }

  @override
  CloveceAction demo(Map<String, Object> demo, CloveceState s) =>
      CloveceAction.move(Seat.fromId(demo['by'] as String), demo['piece'] as int);

  @override
  bool matches(Map<String, Object> expect, CloveceAction action, CloveceState s) {
    if (action.op != CloveceOp.move) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['piece'] != null && expect['piece'] != action.piece) return false;
    return true;
  }

  @override
  List<CloveceAction> legal(CloveceState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  CloveceState apply(CloveceState s, CloveceAction action) => rules.apply(s, action);
}
