import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/mankala/tutorial.yaml: setup `{a, b, stores, turn}` (`a` pits 0–5, `b` pits 7–12, `stores`
/// `[A, B]`; without `a`/`b` the start position), demo `{by, pit}`, expect `{by, pit}` (any subset). Pure Dart.
class MankalaTutorial implements TutorialAdapter<MankalaState, MankalaAction> {
  MankalaTutorial(this.rules, this.config);

  final MankalaRules rules;
  final MankalaConfig config;

  @override
  MankalaState setup(Map<String, Object> setup) {
    List<int> side(String k) => (setup[k] as List?)?.cast<int>() ?? List.filled(6, config.stones);
    final stores = (setup['stores'] as List?)?.cast<int>() ?? const [0, 0];
    return MankalaState(
      config: config,
      pits: List.unmodifiable([...side('a'), stores[0], ...side('b'), stores[1]]),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  MankalaAction demo(Map<String, Object> demo, MankalaState s) =>
      MankalaAction(Seat.fromId(demo['by'] as String), demo['pit'] as int);

  @override
  bool matches(Map<String, Object> expect, MankalaAction action, MankalaState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['pit'] != null && expect['pit'] != action.pit) return false;
    return true;
  }

  @override
  List<MankalaAction> legal(MankalaState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  MankalaState apply(MankalaState s, MankalaAction action) => rules.apply(s, action);
}
