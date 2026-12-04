import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/kostky/tutorial.yaml (specs/games/kostky.md "Průvodce") through the contract v2 adapter
/// (the vendored rules stay untouched): setup `{turn, dice, rolls, seed}` (fixed dice so every expect can be met;
/// `seed` picks the next rolls); demo `{by, op: roll|score, keep, cat}`; expect `{by, op, keep, cat}` (any subset).
/// The player is seat A. Pure Dart.
class KostkyTutorial implements TutorialAdapter<KostkyV2State, KostkyV2Action> {
  KostkyTutorial(this.table);

  /// Started by the game (its config is the one the tutorial plays with).
  final KostkyTable table;

  @override
  KostkyV2State setup(Map<String, Object> setup) {
    final empty = List<int>.unmodifiable(List.filled(kostkyCats, -1));
    return KostkyV2State(
      KostkyState(
        player: empty,
        ai: empty,
        turn: setup['turn'] == 'b' ? 'ai' : 'player',
        round: 1,
        dice: List.unmodifiable((setup['dice'] as List? ?? const []).cast<int>()),
        rolls: setup['rolls'] as int? ?? 0,
        over: false,
        rng: Prng(setup['seed'] as int? ?? 1).state,
      ),
    );
  }

  KostkyV2Action _action(Map<String, Object> m) {
    final by = Seat.fromId(m['by'] as String);
    return m['op'] == 'score'
        ? KostkyV2Action.score(by, m['cat'] as int)
        : KostkyV2Action.roll(by, List.unmodifiable((m['keep'] as List? ?? const []).cast<int>()));
  }

  @override
  KostkyV2Action demo(Map<String, Object> demo, KostkyV2State s) => _action(demo);

  @override
  bool matches(Map<String, Object> expect, KostkyV2Action action, KostkyV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op) return false;
    if (expect['cat'] != null && expect['cat'] != action.cat) return false;
    final keep = expect['keep'];
    if (keep != null) {
      final want = (keep as List).cast<int>();
      if (want.length != action.keep.length) return false;
      for (var i = 0; i < want.length; i++) {
        if (want[i] != action.keep[i]) return false;
      }
    }
    return true;
  }

  @override
  List<KostkyV2Action> legal(KostkyV2State s) => table.legalActions(s, s.turn);

  @override
  KostkyV2State apply(KostkyV2State s, KostkyV2Action action) => table.apply(s, action);
}
