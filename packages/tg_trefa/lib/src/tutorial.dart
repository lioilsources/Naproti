import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/trefa/tutorial.yaml: setup `{target, turn, round, rolledA: {dice, faces}, score, rng}`,
/// demo `{by, dice}`, expect `{by, reach, count}` (any subset): `reach` = the dice can hit the target exactly,
/// `count` = number of dice. Pure Dart.
class TrefaTutorial implements TutorialAdapter<TrefaState, TrefaAction> {
  TrefaTutorial(this.rules, this.config);

  final TrefaRules rules;
  final TrefaConfig config;

  @override
  TrefaState setup(Map<String, Object> setup) {
    final rolled = (setup['rolledA'] as Map?)?.cast<String, Object>();
    final dice = (rolled?['dice'] as List?)?.cast<int>() ?? const <int>[];
    final faces = (rolled?['faces'] as List?)?.cast<int>() ?? const <int>[];
    return TrefaState(
      config: config,
      target: setup['target'] as int,
      round: setup['round'] as int? ?? 0,
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      dice: [List.unmodifiable(dice), const []],
      faces: [List.unmodifiable(faces), const []],
      score: List.unmodifiable((setup['score'] as List?)?.cast<int>() ?? const [0, 0]),
      last: TrefaRound.none,
      over: false,
      winner: null,
      rng: setup['rng'] as int? ?? 1,
    );
  }

  @override
  TrefaAction demo(Map<String, Object> demo, TrefaState s) =>
      TrefaAction(Seat.fromId(demo['by'] as String), List.unmodifiable((demo['dice'] as List).cast<int>()));

  /// True when [dice] can hit [target] exactly: at least one pip per die, at most all sides.
  static bool canReach(List<int> dice, int target) => dice.length <= target && target <= dice.fold(0, (x, y) => x + y);

  @override
  bool matches(Map<String, Object> expect, TrefaAction action, TrefaState s) {
    if (expect['by'] != null && expect['by'] != action.by.id) return false;
    if (expect['count'] != null && expect['count'] != action.dice.length) return false;
    if (expect['reach'] == true && !canReach(action.dice, s.target)) return false;
    return true;
  }

  @override
  List<TrefaAction> legal(TrefaState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  TrefaState apply(TrefaState s, TrefaAction action) => rules.apply(s, action);
}
