import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial plays without scatter, so the guide's demo roll goes where the guide says.
BowlingV2Config bowlingTutorialConfig(TuningGamesBowling t) =>
    BowlingV2Config.fromJson({...bowlingConfigJson(t), 'scatter': List<int>.filled(t.scatter.length, 0)});

/// Reads content/games/bowling/tutorial.yaml: setup `{turn, standing: [pin indices 0–9]}` (standing pins of the
/// seat's lane, its second roll of frame 1 when not all stand), demo `{by, x, aim, power}`, expect `{by}` (any
/// roll of that seat counts: a child's swipe is never exact). Pure Dart.
class BowlingTutorial implements TutorialAdapter<BowlingV2State, BowlingV2Action> {
  BowlingTutorial(this.table, this.config, {this.seed = 1});

  final BowlingTable table;
  final BowlingV2Config config;
  final int seed;

  @override
  BowlingV2State setup(Map<String, Object> setup) {
    final s = table.start(config, seed);
    final turn = Seat.fromId(setup['turn'] as String? ?? 'a');
    final pins = (setup['standing'] as List?)?.cast<int>();
    var lane = s.lane(turn);
    if (pins != null) {
      final standing = [for (var i = 0; i < 10; i++) pins.contains(i)];
      final down = 10 - pins.length;
      lane = BowlingState(
        frame: 1,
        roll: 2,
        standing: List.unmodifiable(standing),
        rolls: List.unmodifiable([down]),
        score: bowlingScore([down], config.frames),
        lastKnocked: down,
        over: false,
        rng: lane.rng,
      );
    }
    return BowlingV2State(
      config: config,
      a: turn == Seat.a ? lane : s.a,
      b: turn == Seat.b ? lane : s.b,
      turn: turn,
      over: false,
    );
  }

  @override
  BowlingV2Action demo(Map<String, Object> demo, BowlingV2State s) => BowlingV2Action.roll(
    Seat.fromId(demo['by'] as String),
    demo['x'] as int,
    demo['aim'] as int,
    demo['power'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, BowlingV2Action action, BowlingV2State s) {
    if (action.by == null) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Rolls are continuous: the list holds the rules' sample, but [List.contains] accepts any roll of the seat to
  /// move within the rules' limits (TutorialRun checks legality with `contains`).
  @override
  List<BowlingV2Action> legal(BowlingV2State s) {
    if (s.over) return const [];
    final c = s.config.of(s.turn);
    return _ShotList(
      table.legalActions(s, s.turn),
      (a) => a.by == s.turn && a.x >= c.ballR && a.x <= c.laneW - c.ballR && a.power >= 1 && a.power <= 100,
    );
  }

  @override
  BowlingV2State apply(BowlingV2State s, BowlingV2Action action) => table.apply(s, action);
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
