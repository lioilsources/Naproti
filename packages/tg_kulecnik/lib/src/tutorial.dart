import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial plays the normal table (the rules have no scatter; only the AI aims with one).
KulecnikV2Config kulecnikTutorialConfig(TuningGamesKulecnik t) => KulecnikV2Config.fromJson(kulecnikConfigJson(t));

/// Reads content/games/kulecnik/tutorial.yaml: setup `{cue: [x, y], balls: [[n, x, y], …], turn, group}` (only the
/// listed balls are on the table, `group` is A's group, the break is over), demo `{by, x, y, power}`, expect `{by}`
/// (any shot of that seat counts: a child's drag is never exact). Pure Dart.
class KulecnikTutorial implements TutorialAdapter<KulecnikV2State, KulecnikV2Action> {
  KulecnikTutorial(this.table, this.config);

  final KulecnikTable table;
  final KulecnikV2Config config;

  @override
  KulecnikV2State setup(Map<String, Object> setup) {
    final s0 = table.start(config);
    final balls = [for (final b in s0.balls) Ball(b.x, b.y, false)];
    final cue = (setup['cue'] as List).cast<int>();
    balls[0] = Ball(cue[0], cue[1], true);
    for (final b in (setup['balls'] as List? ?? const [])) {
      final v = (b as List).cast<int>();
      balls[v[0]] = Ball(v[1], v[2], true);
    }
    final inner = KulecnikState(
      balls: List.unmodifiable(balls),
      turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
      playerGroup: setup['group'] as String? ?? '',
      shots: 1,
      last: LastShot.none,
      winner: '',
      over: false,
    );
    return KulecnikV2State(config, inner);
  }

  @override
  KulecnikV2Action demo(Map<String, Object> demo, KulecnikV2State s) => KulecnikV2Action.shot(
    Seat.fromId(demo['by'] as String),
    demo['x'] as int,
    demo['y'] as int,
    demo['power'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, KulecnikV2Action action, KulecnikV2State s) {
    if (!action.isShot) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Shots are continuous: the list holds the rules' sample, but [List.contains] asks the rules' `isLegal`
  /// (TutorialRun checks legality with `contains`).
  @override
  List<KulecnikV2Action> legal(KulecnikV2State s) {
    if (s.over) return const [];
    return _ShotList(table.legalActions(s, s.turn), (a) => table.isLegal(s, s.turn, a));
  }

  @override
  KulecnikV2State apply(KulecnikV2State s, KulecnikV2Action action) => table.apply(s, action);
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
