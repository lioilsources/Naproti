import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/zajic/tutorial.yaml: setup `{hounds, hare, turn}`, demo `{by, from, to}`,
/// expect `{by, piece, from, to}` (any subset). Pure Dart.
class ZajicTutorial implements TutorialAdapter<ZajicState, ZajicAction> {
  ZajicTutorial(this.rules, this.config);

  final ZajicRules rules;
  final ZajicConfig config;

  @override
  ZajicState setup(Map<String, Object> setup) {
    final b = List.filled(zajicPoints, '.');
    for (final h in (setup['hounds'] as List).cast<int>()) {
      b[h] = 'p';
    }
    b[setup['hare'] as int] = 'z';
    return ZajicState(
      config: config,
      board: b.join(),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      stall: 0,
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  ZajicAction demo(Map<String, Object> demo, ZajicState s) =>
      ZajicAction(Seat.fromId(demo['by'] as String), demo['from'] as int, demo['to'] as int);

  @override
  bool matches(Map<String, Object> expect, ZajicAction action, ZajicState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['from'] != null && expect['from'] != action.from) return false;
    if (expect['to'] != null && expect['to'] != action.to) return false;
    final piece = expect['piece'];
    if (piece != null && s.board[action.from] != (piece == 'hound' ? 'p' : 'z')) return false;
    return true;
  }

  @override
  List<ZajicAction> legal(ZajicState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  ZajicState apply(ZajicState s, ZajicAction action) => rules.apply(s, action);
}
