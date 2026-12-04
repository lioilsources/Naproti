import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial plays without scatter, so the guide's demo shot lands where the guide says.
KulickyConfig kulickyTutorialConfig(TuningGamesKulicky t) {
  final none = List<int>.filled(t.scatter.length, 0);
  return kulickyConfigOf(t, scatterA: none, scatterB: none);
}

/// Reads content/games/kulicky/tutorial.yaml: setup `{turn, shotA: [x, y]}`, demo `{by, x, y}`,
/// expect `{by}` (any shot of that seat counts: a child's flick is never exact). Pure Dart.
class KulickyTutorial implements TutorialAdapter<KulickyV2State, KulickyV2Action> {
  KulickyTutorial(this.table, this.config, {this.seed = 1});

  final KulickyTable table;
  final KulickyConfig config;
  final int seed;

  @override
  KulickyV2State setup(Map<String, Object> setup) {
    var s = table.start(config, seed).inner;
    final shot = (setup['shotA'] as List?)?.cast<int>();
    if (shot != null) {
      final x = shot[0], y = shot[1];
      s = s.copyWith(playerShot: KulickyShot(x, y, x * x + y * y <= table.holeROf(Seat.a) * table.holeROf(Seat.a)));
    }
    return KulickyV2State(s.copyWith(turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai'));
  }

  @override
  KulickyV2Action demo(Map<String, Object> demo, KulickyV2State s) =>
      KulickyV2Action(Seat.fromId(demo['by'] as String), demo['x'] as int, demo['y'] as int, 1);

  @override
  bool matches(Map<String, Object> expect, KulickyV2Action action, KulickyV2State s) {
    if (action.by == null) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Aims are continuous: the list holds the rules' sample, but [List.contains] accepts any shot of the seat to
  /// move at a level of its row (TutorialRun checks legality with `contains`).
  @override
  List<KulickyV2Action> legal(KulickyV2State s) {
    if (s.over) return const [];
    final row = s.turn == Seat.a ? config.scatter : config.aiScatter;
    return _ShotList(table.legalActions(s, s.turn), (a) => a.by == s.turn && a.level >= 1 && a.level <= row.length);
  }

  @override
  KulickyV2State apply(KulickyV2State s, KulickyV2Action action) => table.apply(s, action);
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
