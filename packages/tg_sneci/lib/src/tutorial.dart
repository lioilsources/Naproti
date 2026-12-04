import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/sneci/tutorial.yaml: setup `{pos, owner, turn, rng}` (`owner` like the state: `a`, `b`, `.`),
/// demo `{by, op: pick, snail}` or `{by, op: roll}`, expect `{by, op, snail}` (any subset). Pure Dart.
class SneciTutorial implements TutorialAdapter<SneciState, SneciAction> {
  SneciTutorial(this.rules, this.config);

  final SneciRules rules;
  final SneciConfig config;

  @override
  SneciState setup(Map<String, Object> setup) {
    final owner = setup['owner'] as String? ?? '......';
    return SneciState(
      config: config,
      pos: List.unmodifiable((setup['pos'] as List).cast<int>()),
      owner: List.unmodifiable([for (final ch in owner.split('')) ch == '.' ? null : Seat.fromId(ch)]),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      last: 0,
      over: false,
      winner: null,
      rng: setup['rng'] as int? ?? 1,
    );
  }

  @override
  SneciAction demo(Map<String, Object> demo, SneciState s) {
    final by = Seat.fromId(demo['by'] as String);
    return demo['op'] == 'pick' ? SneciAction.pick(by, demo['snail'] as int) : SneciAction.roll(by);
  }

  @override
  bool matches(Map<String, Object> expect, SneciAction action, SneciState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    if (expect['snail'] != null && expect['snail'] != action.snail) return false;
    return true;
  }

  @override
  List<SneciAction> legal(SneciState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  SneciState apply(SneciState s, SneciAction action) => rules.apply(s, action);
}
