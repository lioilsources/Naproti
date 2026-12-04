import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/ctyri/tutorial.yaml over the real rules (specs/games/ctyri.md "Průvodce"). setup
/// `{cols, turn}`: seven strings, each a column's discs from its bottom (`a`/`b`); demo `{by, col}`; expect
/// `{by, col, wins}` (any subset; `wins: true` = the drop wins). [rules] must be started.
class CtyriTutorial implements TutorialAdapter<CtyriV2State, CtyriV2Action> {
  CtyriTutorial(this.rules);

  final CtyriTable rules;

  @override
  CtyriV2State setup(Map<String, Object> setup) {
    final b = List.filled(cols * rows, '.');
    final stacks = ((setup['cols'] as List?) ?? const []).cast<String>();
    for (var c = 0; c < stacks.length && c < cols; c++) {
      for (var k = 0; k < stacks[c].length; k++) {
        // GTT characters: `x` seat A, `o` seat B; row 0 is the top, so the bottom is row rows − 1.
        b[(rows - 1 - k) * cols + c] = stacks[c][k] == 'a' ? 'x' : 'o';
      }
    }
    return CtyriV2State(
      CtyriState(
        board: b.join(),
        turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
        moves: b.where((ch) => ch == 'x').length, // moves of seat A so far
        over: false,
        winner: '',
        rng: 0,
      ),
    );
  }

  @override
  CtyriV2Action demo(Map<String, Object> demo, CtyriV2State s) =>
      CtyriV2Action(Seat.fromId(demo['by'] as String), demo['col'] as int);

  @override
  bool matches(Map<String, Object> expect, CtyriV2Action action, CtyriV2State s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['col'] != null && expect['col'] != action.col) return false;
    if (expect['wins'] == true && rules.apply(s, action).winner != by) return false;
    return true;
  }

  @override
  List<CtyriV2Action> legal(CtyriV2State s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  CtyriV2State apply(CtyriV2State s, CtyriV2Action action) => rules.apply(s, action);
}
