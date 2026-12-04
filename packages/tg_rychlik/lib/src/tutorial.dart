import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/rychlik/tutorial.yaml (specs/games/rychlik.md "Průvodce"). Cards are given by value 1…ranks:
/// setup `{a: [values], b: [values], piles: [v0, v1], side: [[values], [values]], stock: [values]}` (side and
/// stock optional; `stock` refills both rows); demo `{by: a|b|clock, slot, pile}`; expect `{by, slot, pile}` (any
/// subset). The player is seat A; the guide's seat B only shows. Pure Dart.
class RychlikTutorial implements TutorialAdapter<RychlikState, RychlikAction> {
  RychlikTutorial(this.rules, this.config);

  final RychlikRules rules;
  final RychlikConfig config;

  /// A card id of value [v] (1…ranks) in colour [c].
  int _card(int v, int c) => (c % config.colors) * config.ranks + v - 1;

  List<int> _ints(Object? o) => o == null ? const [] : (o as List).cast<int>();

  @override
  RychlikState setup(Map<String, Object> setup) {
    final a = _ints(setup['a']), b = _ints(setup['b']);
    final stock = _ints(setup['stock']);
    final piles = _ints(setup['piles']);
    final side = setup['side'] == null ? const <List<int>>[[], []] : [for (final p in setup['side'] as List) _ints(p)];
    return RychlikState(
      config: config,
      rows: [
        [for (var i = 0; i < config.row; i++) i < a.length ? _card(a[i], i) : -1],
        [for (var i = 0; i < config.row; i++) i < b.length ? _card(b[i], i + 2) : -1],
      ],
      stocks: [
        for (var s = 0; s < 2; s++) [for (var i = 0; i < stock.length; i++) _card(stock[i], i + 1 + s)],
      ],
      piles: [
        for (var p = 0; p < 2; p++) [_card(piles[p], p + 1)],
      ],
      side: [
        for (var p = 0; p < 2; p++) [for (var i = 0; i < side[p].length; i++) _card(side[p][i], i + p + 3)],
      ],
      plays: const [0, 0],
      run: 0,
      runSeat: null,
      stalls: 0,
      over: false,
      winner: null,
      rng: 1,
    );
  }

  @override
  RychlikAction demo(Map<String, Object> demo, RychlikState s) => demo['by'] == 'clock'
      ? const RychlikAction.flip()
      : RychlikAction.play(Seat.fromId(demo['by'] as String), demo['slot'] as int, demo['pile'] as int);

  @override
  bool matches(Map<String, Object> expect, RychlikAction action, RychlikState s) {
    if (action.op != RychlikOp.play) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['slot'] != null && expect['slot'] != action.slot) return false;
    if (expect['pile'] != null && expect['pile'] != action.pile) return false;
    return true;
  }

  @override
  List<RychlikAction> legal(RychlikState s) => [
    ...rules.plays(s, Seat.a),
    ...rules.plays(s, Seat.b),
    if (rules.stalled(s)) const RychlikAction.flip(),
  ];

  @override
  RychlikState apply(RychlikState s, RychlikAction action) => rules.apply(s, action);
}
