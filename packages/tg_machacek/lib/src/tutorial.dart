import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/machacek/tutorial.yaml (specs/games/machacek.md "Průvodce"): setup `{holder, phase, roll,
/// claim, livesA, livesB, seed}` (fixed dice under the cup as a code like 42; `seed` decides the next roll);
/// demo `{by, op, v}`; expect `{by, op, v}` (any subset). The player is seat A. Pure Dart.
class MachacekTutorial implements TutorialAdapter<MachacekState, MachacekAction> {
  MachacekTutorial(this.rules, this.config);

  final MachacekRules rules;
  final MachacekConfig config;

  @override
  MachacekState setup(Map<String, Object> setup) => MachacekState(
    config: config,
    livesA: setup['livesA'] as int? ?? config.lives,
    livesB: setup['livesB'] as int? ?? config.lives,
    holder: Seat.fromId(setup['holder'] as String? ?? 'a'),
    phase: MachacekPhase.values.byName(setup['phase'] as String? ?? 'roll'),
    roll: setup['roll'] as int? ?? 0,
    claim: setup['claim'] as int? ?? 0,
    outcome: '',
    loser: null,
    turns: 0,
    winner: null,
    rng: Prng(setup['seed'] as int? ?? 1).state,
  );

  MachacekAction _action(Map<String, Object> m) =>
      MachacekAction(Seat.fromId(m['by'] as String), MachacekOp.values.byName(m['op'] as String), m['v'] as int? ?? 0);

  @override
  MachacekAction demo(Map<String, Object> demo, MachacekState s) => _action(demo);

  @override
  bool matches(Map<String, Object> expect, MachacekAction action, MachacekState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    if (expect['v'] != null && expect['v'] != action.v) return false;
    return true;
  }

  @override
  List<MachacekAction> legal(MachacekState s) {
    final seat = rules.toMove(s);
    return seat == null ? const [] : rules.legalActions(s, seat);
  }

  @override
  MachacekState apply(MachacekState s, MachacekAction action) => rules.apply(s, action);
}
