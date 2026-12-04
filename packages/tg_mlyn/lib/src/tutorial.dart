import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/mlyn/tutorial.yaml over the real rules (specs/games/mlyn.md "Průvodce"). Points 0–23 as in
/// the spec. setup `{a, b, handA, handB, turn}` (stones on the board and in hand), demo `{by, from, to, remove}`
/// (`from`/`remove` default −1), expect `{by, from, to, place, mill}` (any subset; `place: true` = a stone from the
/// hand, `mill: true` = the action takes a stone). [rules] must be started (quiet limit, flying).
class MlynTutorial implements TutorialAdapter<MlynV2State, MlynV2Action> {
  MlynTutorial(this.rules);

  final MlynTable rules;

  static List<int> _cells(Map<String, Object> m, String key) => ((m[key] as List?) ?? const []).cast<int>();

  @override
  MlynV2State setup(Map<String, Object> setup) {
    final b = List.filled(24, '.');
    // GTT characters: `w` seat A, `b` seat B.
    for (final i in _cells(setup, 'a')) {
      b[i] = 'w';
    }
    for (final i in _cells(setup, 'b')) {
      b[i] = 'b';
    }
    return MlynV2State(
      MlynState(
        board: b.join(),
        handPlayer: (setup['handA'] as int?) ?? 0,
        handAi: (setup['handB'] as int?) ?? 0,
        turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
        plies: 0,
        quiet: 0,
        over: false,
        winner: '',
        byPieces: false,
        rng: 0,
      ),
    );
  }

  @override
  MlynV2Action demo(Map<String, Object> demo, MlynV2State s) => MlynV2Action(
    Seat.fromId(demo['by'] as String),
    (demo['from'] as int?) ?? -1,
    demo['to'] as int,
    (demo['remove'] as int?) ?? -1,
  );

  @override
  bool matches(Map<String, Object> expect, MlynV2Action action, MlynV2State s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['from'] != null && expect['from'] != action.from) return false;
    if (expect['to'] != null && expect['to'] != action.to) return false;
    if (expect['place'] == true && !action.places) return false;
    if (expect['mill'] == true && action.remove < 0) return false;
    return true;
  }

  @override
  List<MlynV2Action> legal(MlynV2State s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  MlynV2State apply(MlynV2State s, MlynV2Action action) => rules.apply(s, action);
}
