import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/sirky/tutorial.yaml through the v2 adapter (the vendored rules stay untouched):
/// setup `{left, turn, a, b}` (`a`/`b` rounds won), demo `{by, take}`, expect `{by, take}` (any subset).
/// [table] must be started (`init`/`start`) so it knows the config. Pure Dart.
class SirkyTutorial implements TutorialAdapter<SirkyV2State, SirkyV2Action> {
  SirkyTutorial(this.table);

  final SirkyTable table;

  @override
  SirkyV2State setup(Map<String, Object> setup) {
    final turn = setup['turn'] as String? ?? 'a';
    final side = turn == 'a' ? 'player' : 'ai';
    return SirkyV2State(
      SirkyState(
        left: setup['left'] as int? ?? table.config.start,
        turn: side,
        starter: side,
        round: 1,
        player: setup['a'] as int? ?? 0,
        ai: setup['b'] as int? ?? 0,
        over: false,
        rng: Prng(1).state,
      ),
    );
  }

  @override
  SirkyV2Action demo(Map<String, Object> demo, SirkyV2State s) =>
      SirkyV2Action(Seat.fromId(demo['by'] as String), demo['take'] as int);

  @override
  bool matches(Map<String, Object> expect, SirkyV2Action action, SirkyV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['take'] != null && expect['take'] != action.take) return false;
    return true;
  }

  @override
  List<SirkyV2Action> legal(SirkyV2State s) => s.over ? const [] : table.legalActions(s, s.turn);

  @override
  SirkyV2State apply(SirkyV2State s, SirkyV2Action action) => table.apply(s, action);
}
