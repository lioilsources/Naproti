import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/reversi/tutorial.yaml over the real rules (specs/games/reversi.md "Průvodce"). Cells 0–63 by
/// rows from seat B's side. setup `{a, b, turn}`, demo `{by, at}`, expect `{by, at}` (any subset).
/// [rules] must be started.
class ReversiTutorial implements TutorialAdapter<ReversiV2State, ReversiV2Action> {
  ReversiTutorial(this.rules);

  final ReversiTable rules;

  static List<int> _cells(Map<String, Object> m, String key) => ((m[key] as List?) ?? const []).cast<int>();

  @override
  ReversiV2State setup(Map<String, Object> setup) {
    final b = List.filled(64, '.');
    // GTT characters: `x` seat A, `o` seat B.
    for (final i in _cells(setup, 'a')) {
      b[i] = 'x';
    }
    for (final i in _cells(setup, 'b')) {
      b[i] = 'o';
    }
    return ReversiV2State(
      ReversiState(
        board: b.join(),
        turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
        plies: 0,
        passes: 0,
        over: false,
        winner: '',
        byCount: false,
        rng: 0,
      ),
    );
  }

  @override
  ReversiV2Action demo(Map<String, Object> demo, ReversiV2State s) =>
      ReversiV2Action(Seat.fromId(demo['by'] as String), demo['at'] as int);

  @override
  bool matches(Map<String, Object> expect, ReversiV2Action action, ReversiV2State s) {
    final by = action.by;
    if (by == null || action.isPass) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['at'] != null && expect['at'] != action.cell) return false;
    return true;
  }

  @override
  List<ReversiV2Action> legal(ReversiV2State s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  ReversiV2State apply(ReversiV2State s, ReversiV2Action action) => rules.apply(s, action);
}
