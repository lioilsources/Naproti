import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'grid.dart';
import 'rules.dart';

/// Reads content/games/tecky/tutorial.yaml: setup `{size, a, b, turn}` (`a`/`b` edges drawn by that seat; setups
/// close no box), demo `{by, edge}`, expect `{by, edge, safe}` (any subset; `safe: true` = the line gives no box
/// its third side and closes none). Pure Dart.
class TeckyTutorial implements TutorialAdapter<TeckyState, TeckyAction> {
  TeckyTutorial(this.rules, this.config);

  final TeckyRules rules;
  final TeckyConfig config;

  @override
  TeckyState setup(Map<String, Object> setup) {
    final c = TeckyConfig(
      size: setup['size'] as int? ?? config.size,
      aiErrorPct: config.aiErrorPct,
      aiSearchEdges: config.aiSearchEdges,
      aiNodes: config.aiNodes,
      star3Margin: config.star3Margin,
    );
    final g = TeckyGrid(c.size);
    final lines = List.filled(g.edgeCount, '.');
    for (final seat in Seat.values) {
      for (final e in (setup[seat.id] as List? ?? const []).cast<int>()) {
        lines[e] = seat.id;
      }
    }
    return TeckyState(
      config: c,
      lines: lines.join(),
      boxes: '.' * g.boxCount,
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  TeckyAction demo(Map<String, Object> demo, TeckyState s) =>
      TeckyAction(Seat.fromId(demo['by'] as String), demo['edge'] as int);

  @override
  bool matches(Map<String, Object> expect, TeckyAction action, TeckyState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['edge'] != null && expect['edge'] != action.edge) return false;
    if (expect['safe'] == true && !safe(s, action.edge)) return false;
    return true;
  }

  /// Drawing [edge] closes nothing and leaves no box with three sides.
  static bool safe(TeckyState s, int edge) {
    final g = s.grid;
    return g.edgeBoxes[edge].every((b) => g.sides(b, (e) => e == edge || s.lines[e] != '.') < 3);
  }

  @override
  List<TeckyAction> legal(TeckyState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  TeckyState apply(TeckyState s, TeckyAction action) => rules.apply(s, action);
}
