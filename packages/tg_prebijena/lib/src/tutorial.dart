import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/prebijena/tutorial.yaml: setup `{ranks, a, b}` (piles, top card first; card id = suit × ranks +
/// value − 1, `ranks` default 8 and 4 suits, also in the junior game), demo and expect `{by}`. Simultaneous play:
/// the player is seat A, the guide's seat flips only as a demo. Pure Dart.
class PrebijenaTutorial implements TutorialAdapter<PrebijenaState, PrebijenaAction> {
  PrebijenaTutorial(this.rules, this.config);

  final PrebijenaRules rules;
  final PrebijenaConfig config;

  static const _none = <Seat, Flips>{Seat.a: [], Seat.b: []};

  @override
  PrebijenaState setup(Map<String, Object> setup) => PrebijenaState(
    config: PrebijenaConfig(ranks: setup['ranks'] as int? ?? 8, suits: 4, warHidden: config.warHidden),
    piles: {
      Seat.a: (setup['a'] as List).cast<int>(),
      Seat.b: (setup['b'] as List).cast<int>(),
    },
    table: _none,
    last: _none,
    lastWinner: null,
    run: const {Seat.a: 0, Seat.b: 0},
    battles: 0,
    flips: 0,
    over: false,
    winner: null,
    byCap: false,
    rng: 1,
  );

  @override
  PrebijenaAction demo(Map<String, Object> demo, PrebijenaState s) =>
      PrebijenaAction(Seat.fromId(demo['by'] as String));

  @override
  bool matches(Map<String, Object> expect, PrebijenaAction action, PrebijenaState s) =>
      action.by != null && (expect['by'] == null || expect['by'] == action.by!.id);

  @override
  List<PrebijenaAction> legal(PrebijenaState s) => [
    for (final seat in Seat.values) ...rules.legalActions(s, seat),
  ];

  @override
  PrebijenaState apply(PrebijenaState s, PrebijenaAction action) => rules.apply(s, action);
}
