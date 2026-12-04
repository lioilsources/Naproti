import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial plays without scatter, so the guide's demo coin stops where the guide says.
CaraV2Config caraTutorialConfig(TuningGamesCara t) => CaraV2Config.fromTuning(t, scatterA: 0, scatterB: 0);

/// Reads content/games/cara/tutorial.yaml: setup `{turn, coinA}` (A's coin already lying `coinA` mm from the
/// line), demo `{by, y}`, expect `{by}` (any throw of that seat counts: a child's throw is never exact). Pure Dart.
class CaraTutorial implements TutorialAdapter<CaraV2State, CaraV2Action> {
  CaraTutorial(this.table, this.config, {this.seed = 1});

  final CaraTable table;
  final CaraV2Config config;
  final int seed;

  @override
  CaraV2State setup(Map<String, Object> setup) {
    var s = table.start(config, seed).inner;
    final y = setup['coinA'] as int?;
    if (y != null) s = s.copyWith(playerCoin: CaraCoin(y, y > 0));
    return CaraV2State(s.copyWith(turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai'));
  }

  @override
  CaraV2Action demo(Map<String, Object> demo, CaraV2State s) =>
      CaraV2Action(Seat.fromId(demo['by'] as String), demo['y'] as int);

  @override
  bool matches(Map<String, Object> expect, CaraV2Action action, CaraV2State s) {
    if (action.by == null) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Every whole-mm aim of the range: the aims are already a finite list, so `contains` checks any throw.
  @override
  List<CaraV2Action> legal(CaraV2State s) => s.over ? const [] : table.legalActions(s, s.turn);

  @override
  CaraV2State apply(CaraV2State s, CaraV2Action action) => table.apply(s, action);
}
