import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'board.dart';
import 'rules.dart';

/// Reads content/games/vrhcaby/tutorial.yaml: setup `{a, b, bar, off, dice, turn}` (`a`/`b` list one point index
/// 0–23 per checker, in seat A coordinates; without them the start position; `dice: [d1, d2]` is the roll already
/// made, so every step is deterministic), demo `{by, from, to, die}`, expect `{by, from, to, die}` (any subset;
/// `from` 24 = bar, `to` 25 = off). Pure Dart.
class VrhcabyTutorial implements TutorialAdapter<VrhcabyState, VrhcabyAction> {
  VrhcabyTutorial(this.rules, this.config);

  final VrhcabyRules rules;
  final VrhcabyConfig config;

  @override
  VrhcabyState setup(Map<String, Object> setup) {
    final Pos pos;
    if (setup['a'] == null && setup['b'] == null) {
      pos = Pos.start(junior: config.junior);
    } else {
      final points = List.filled(24, 0);
      for (final i in (setup['a'] as List? ?? const []).cast<int>()) {
        points[i]++;
      }
      for (final i in (setup['b'] as List? ?? const []).cast<int>()) {
        points[i]--;
      }
      final bar = (setup['bar'] as List? ?? const [0, 0]).cast<int>();
      final off = (setup['off'] as List? ?? const [0, 0]).cast<int>();
      pos = Pos(points, bar[0], bar[1], off[0], off[1]);
    }
    final roll = (setup['dice'] as List).cast<int>();
    return VrhcabyState(
      config: config,
      pos: pos,
      dice: roll[0] == roll[1] ? List.filled(4, roll[0]) : List.of(roll),
      rolled: List.of(roll),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      turns: 0,
      over: false,
      winner: null,
      rng: Prng(1).state,
    );
  }

  @override
  VrhcabyAction demo(Map<String, Object> demo, VrhcabyState s) => VrhcabyAction.move(
    Seat.fromId(demo['by'] as String),
    demo['from'] as int,
    demo['to'] as int,
    demo['die'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, VrhcabyAction action, VrhcabyState s) {
    if (!action.isMove) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['from'] != null && expect['from'] != action.from) return false;
    if (expect['to'] != null && expect['to'] != action.to) return false;
    if (expect['die'] != null && expect['die'] != action.die) return false;
    return true;
  }

  @override
  List<VrhcabyAction> legal(VrhcabyState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  VrhcabyState apply(VrhcabyState s, VrhcabyAction action) => rules.apply(s, action);
}
