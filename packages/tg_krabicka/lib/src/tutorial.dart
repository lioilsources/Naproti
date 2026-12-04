import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/krabicka/tutorial.yaml: setup `{open, need, dice, rng}` (seat A's box; B's stays full, A to
/// move), demo `{by, op: roll, n}` or `{by, op: shut, tiles}`, expect `{by, op, all}` (any subset; `all` = the shut
/// closes the box). Pure Dart.
class KrabickaTutorial implements TutorialAdapter<KrabickaState, KrabickaAction> {
  KrabickaTutorial(this.rules, this.config);

  final KrabickaRules rules;
  final KrabickaConfig config;

  @override
  KrabickaState setup(Map<String, Object> setup) => KrabickaState(
    config: config,
    open: [List.unmodifiable((setup['open'] as List?)?.cast<int>() ?? config.full), config.full],
    score: const [0, 0],
    banked: const [0, 0],
    shut: const [0, 0],
    turn: Seat.a,
    round: 1,
    need: setup['need'] as int? ?? 0,
    dice: List.unmodifiable((setup['dice'] as List?)?.cast<int>() ?? const <int>[]),
    plies: 0,
    over: false,
    winner: null,
    rng: setup['rng'] as int? ?? 1,
    spare: config.extraRolls,
  );

  @override
  KrabickaAction demo(Map<String, Object> demo, KrabickaState s) {
    final by = Seat.fromId(demo['by'] as String);
    return demo['op'] == 'shut'
        ? KrabickaAction.shut(by, List.unmodifiable((demo['tiles'] as List).cast<int>()))
        : KrabickaAction.roll(by, demo['n'] as int? ?? config.dice.length);
  }

  @override
  bool matches(Map<String, Object> expect, KrabickaAction action, KrabickaState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    if (expect['all'] == true && action.tiles.length != s.openOf(s.turn).length) return false;
    return true;
  }

  @override
  List<KrabickaAction> legal(KrabickaState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  KrabickaState apply(KrabickaState s, KrabickaAction action) => rules.apply(s, action);
}
