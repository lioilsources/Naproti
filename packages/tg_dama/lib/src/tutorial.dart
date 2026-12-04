import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/dama/tutorial.yaml over the real rules (specs/games/dama.md "Průvodce"). Squares 0–31 as in
/// the spec. setup `{a, A, b, B, turn}` (men and kings of each seat), demo `{by, path}`, expect `{by, from, to,
/// capture}` (any subset; `capture: true` = the move takes a piece). [rules] must be started (quiet limit).
class DamaTutorial implements TutorialAdapter<DamaV2State, DamaV2Action> {
  DamaTutorial(this.rules);

  final DamaTable rules;

  static List<int> _cells(Map<String, Object> m, String key) => ((m[key] as List?) ?? const []).cast<int>();

  @override
  DamaV2State setup(Map<String, Object> setup) {
    final b = List.filled(32, '.');
    // GTT characters: `w`/`W` seat A, `b`/`B` seat B.
    for (final (key, ch) in [('a', 'w'), ('A', 'W'), ('b', 'b'), ('B', 'B')]) {
      for (final i in _cells(setup, key)) {
        b[i] = ch;
      }
    }
    return DamaV2State(
      DamaState(
        board: b.join(),
        turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
        plies: 0,
        quiet: 0,
        over: false,
        winner: '',
        byMaterial: false,
        rng: 0,
      ),
    );
  }

  @override
  DamaV2Action demo(Map<String, Object> demo, DamaV2State s) =>
      DamaV2Action(Seat.fromId(demo['by'] as String), List.unmodifiable(_cells(demo, 'path')));

  @override
  bool matches(Map<String, Object> expect, DamaV2Action action, DamaV2State s) {
    final by = action.by;
    if (by == null || action.path.isEmpty) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['from'] != null && expect['from'] != action.path.first) return false;
    if (expect['to'] != null && expect['to'] != action.path.last) return false;
    if (expect['capture'] == true) {
      final next = rules.apply(s, action);
      if (!rules.events(s, action, next).any((e) => e.type == GameEventType.captured)) return false;
    }
    return true;
  }

  @override
  List<DamaV2Action> legal(DamaV2State s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  DamaV2State apply(DamaV2State s, DamaV2Action action) => rules.apply(s, action);
}
