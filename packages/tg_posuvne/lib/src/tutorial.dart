import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'table_rules.dart';

/// Reads content/games/posuvne/tutorial.yaml over the real race rules: setup `{tiles}` (n² numbers by rows, 0 the
/// gap; both seats get the same board), demo `{by, tile}`, expect `{by, tile}` (any subset). Pure Dart.
class PosuvneTutorial implements TutorialAdapter<PosuvneTableState, PosuvneTableAction> {
  PosuvneTutorial(this.rules, this.config);

  final PosuvneTable rules;
  final PosuvneTableConfig config;

  @override
  PosuvneTableState setup(Map<String, Object> setup) {
    final tiles = List<int>.unmodifiable((setup['tiles'] as List).cast<int>());
    return PosuvneTableState(
      config: config,
      tilesA: tiles,
      tilesB: tiles,
      movesA: 0,
      movesB: 0,
      par: 1,
      winner: null,
      over: false,
      rng: 0,
    );
  }

  @override
  PosuvneTableAction demo(Map<String, Object> demo, PosuvneTableState s) =>
      PosuvneTableAction(Seat.fromId(demo['by'] as String), demo['tile'] as int);

  @override
  bool matches(Map<String, Object> expect, PosuvneTableAction action, PosuvneTableState s) {
    if (action.isTimeout) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['tile'] != null && expect['tile'] != action.tile) return false;
    return true;
  }

  @override
  List<PosuvneTableAction> legal(PosuvneTableState s) => [
    for (final seat in Seat.values) ...rules.legalActions(s, seat),
  ];

  @override
  PosuvneTableState apply(PosuvneTableState s, PosuvneTableAction action) => rules.apply(s, action);
}
