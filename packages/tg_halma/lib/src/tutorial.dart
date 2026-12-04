import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/halma/tutorial.yaml: setup `{size, corner, a, b, turn}` (squares of each seat's pieces, by rows
/// from seat B's side; the position goes through the config `board`), demo `{by, from, to}`, expect
/// `{by, from, to, goal}` (any subset; `goal: true` = the move ends in the mover's goal corner). Pure Dart.
class HalmaTutorial implements TutorialAdapter<HalmaState, HalmaAction> {
  HalmaTutorial(this.rules, this.config);

  final HalmaRules rules;
  final HalmaConfig config;

  @override
  HalmaState setup(Map<String, Object> setup) {
    final size = setup['size'] as int? ?? config.size;
    final b = List.filled(size * size, '.');
    for (final seat in Seat.values) {
      for (final sq in (setup[seat.id] as List? ?? const []).cast<int>()) {
        b[sq] = seat.id;
      }
    }
    final s = rules.init({
      ...config.toJson(),
      'size': size,
      'corner': setup['corner'] as int? ?? config.corner,
      'board': b.join(),
    }, 1);
    return s.copy(turn: Seat.fromId(setup['turn'] as String? ?? 'a'));
  }

  @override
  HalmaAction demo(Map<String, Object> demo, HalmaState s) =>
      HalmaAction(Seat.fromId(demo['by'] as String), demo['from'] as int, demo['to'] as int);

  @override
  bool matches(Map<String, Object> expect, HalmaAction action, HalmaState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['from'] != null && expect['from'] != action.from) return false;
    if (expect['to'] != null && expect['to'] != action.to) return false;
    if (expect['goal'] == true && !s.geo.inGoal(action.by!, action.to)) return false;
    return true;
  }

  @override
  List<HalmaAction> legal(HalmaState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  HalmaState apply(HalmaState s, HalmaAction action) => rules.apply(s, action);
}
