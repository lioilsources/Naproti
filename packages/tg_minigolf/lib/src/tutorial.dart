import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'table_rules.dart';

/// The tutorial plays without scatter, so the guide's demo putt ends where the guide says.
MinigolfTableConfig minigolfTutorialConfig(TuningGamesMinigolf g) =>
    MinigolfTableConfig.fromTuning(g, scatterA: 0, scatterB: 0);

/// Reads content/games/minigolf/tutorial.yaml: setup `{hole, turn, ballA: [x, y]}` (u), demo `{by, x, y, power}`,
/// expect `{by}` (any legal putt of that seat counts: a child's pull is never exact). Pure Dart.
class MinigolfTutorial implements TutorialAdapter<MinigolfV2State, MinigolfV2Action> {
  MinigolfTutorial(this.table, this.config, {this.seed = 1});

  final MinigolfTable table;
  final MinigolfTableConfig config;
  final int seed;

  @override
  MinigolfV2State setup(Map<String, Object> setup) {
    final n = setup['hole'] as int? ?? 1;
    final h = config.hole(n);
    final s = table.start(config, seed);
    final tee = s.a.copyWith(x: h.sx, y: h.sy);
    final at = (setup['ballA'] as List?)?.cast<int>();
    return s.copyWith(
      hole: n,
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      a: at == null ? tee : tee.copyWith(x: at[0], y: at[1]),
      b: s.b.copyWith(x: h.sx, y: h.sy),
    );
  }

  @override
  MinigolfV2Action demo(Map<String, Object> demo, MinigolfV2State s) => MinigolfV2Action.putt(
    Seat.fromId(demo['by'] as String),
    demo['x'] as int,
    demo['y'] as int,
    demo['power'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, MinigolfV2Action action, MinigolfV2State s) {
    if (!action.isPutt) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Putts are continuous: the list holds the rules' candidates, but [List.contains] accepts any legal putt
  /// (TutorialRun checks legality with `contains`).
  @override
  List<MinigolfV2Action> legal(MinigolfV2State s) =>
      s.over ? const [] : _ShotList(table.legalActions(s, s.turn), (a) => table.legal(s, a));

  @override
  MinigolfV2State apply(MinigolfV2State s, MinigolfV2Action action) => table.apply(s, action);
}

/// A finite sample of continuous shots whose [contains] asks [isLegal] instead (the shot need not be in the sample).
class _ShotList<A> extends ListBase<A> {
  _ShotList(this.sample, this.isLegal);

  final List<A> sample;
  final bool Function(A action) isLegal;

  @override
  int get length => sample.length;

  @override
  set length(int n) => throw UnsupportedError('_ShotList is read-only');

  @override
  A operator [](int i) => sample[i];

  @override
  void operator []=(int i, A value) => throw UnsupportedError('_ShotList is read-only');

  @override
  bool contains(Object? element) => element is A && isLegal(element);
}
