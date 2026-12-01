import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/ovecky/tutorial.yaml: setup `{sheep, wolf, turn}`, demo `{by, from, to}`,
/// expect `{by, piece, from, to}` (any subset). Pure Dart.
class OveckyTutorial implements TutorialAdapter<OveckyState, OveckyAction> {
  OveckyTutorial(this.rules, this.config);

  final OveckyRules rules;
  final OveckyConfig config;

  @override
  OveckyState setup(Map<String, Object> setup) {
    final b = List.filled(oveckySide * oveckySide, '.');
    for (final s in (setup['sheep'] as List).cast<int>()) {
      b[s] = 's';
    }
    b[setup['wolf'] as int] = 'w';
    return OveckyState(
      config: config,
      board: b.join(),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  OveckyAction demo(Map<String, Object> demo, OveckyState s) =>
      OveckyAction(Seat.fromId(demo['by'] as String), demo['from'] as int, demo['to'] as int);

  @override
  bool matches(Map<String, Object> expect, OveckyAction action, OveckyState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['from'] != null && expect['from'] != action.from) return false;
    if (expect['to'] != null && expect['to'] != action.to) return false;
    final piece = expect['piece'];
    if (piece != null && s.board[action.from] != (piece == 'sheep' ? 's' : 'w')) return false;
    return true;
  }

  @override
  List<OveckyAction> legal(OveckyState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  OveckyState apply(OveckyState s, OveckyAction action) => rules.apply(s, action);
}
