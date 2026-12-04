import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'config.dart';
import 'rules.dart';
import 'throw.dart';

/// Reads content/games/plechovky/tutorial.yaml over the real rules (specs/games/plechovky.md "Průvodce").
/// setup `{turn, balls, down: [cans already fallen]}` (a fresh pyramid otherwise), demo `{by, x, angle, power}`,
/// expect `{by, down}` (`down: true` = the ball must bring at least one can down). Pure Dart.
class PlechovkyTutorial implements TutorialAdapter<PlechovkyState, PlechovkyAction> {
  PlechovkyTutorial(this.rules, this.config);

  final PlechovkyRules rules;
  final PlechovkyConfig config;

  @override
  PlechovkyState setup(Map<String, Object> setup) {
    final down = (setup['down'] as List? ?? const []).cast<int>();
    final fresh = freshPyramid(config);
    return PlechovkyState(
      config: config,
      round: 1,
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      balls: setup['balls'] as int? ?? 0,
      cans: List.unmodifiable([
        for (var i = 0; i < fresh.length; i++) Can(fresh[i].x, fresh[i].y, !down.contains(i)),
      ]),
      scoresA: const [],
      scoresB: const [],
      last: const PlechovkyLast(),
      over: false,
    );
  }

  @override
  PlechovkyAction demo(Map<String, Object> demo, PlechovkyState s) => PlechovkyAction(
    Seat.fromId(demo['by'] as String),
    demo['x'] as int,
    demo['angle'] as int,
    demo['power'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, PlechovkyAction action, PlechovkyState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['down'] == true && rules.simulate(s, action).down.isEmpty) return false;
    return true;
  }

  /// The rules' sample of throws, but any legal throw counts as contained: a child's throw is continuous.
  @override
  List<PlechovkyAction> legal(PlechovkyState s) => s.over
      ? const []
      : _Throws(rules.legalActions(s, s.turn), (a) => a.by != null && rules.isLegal(s, a.by!, a));

  @override
  PlechovkyState apply(PlechovkyState s, PlechovkyAction action) => rules.apply(s, action);
}

/// A sample of continuous actions whose [contains] asks the rules (`isLegal`) instead of the sample.
class _Throws<A> extends ListBase<A> {
  _Throws(this._sample, this._legal);

  final List<A> _sample;
  final bool Function(A a) _legal;

  @override
  int get length => _sample.length;
  @override
  set length(int n) => throw UnsupportedError('read-only');
  @override
  A operator [](int i) => _sample[i];
  @override
  void operator []=(int i, A v) => throw UnsupportedError('read-only');
  @override
  bool contains(Object? element) => element is A && _legal(element);
}
