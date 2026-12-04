import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'slide.dart';

/// Reads content/games/soupana/tutorial.yaml over the real rules (specs/games/soupana.md "Průvodce").
/// setup `{a: [[x, y]], b: [[x, y]], starter, thrown}` (stones in u, rules frame; ids by throw order, the starter's
/// stones first), demo `{by, angle, power}`, expect `{by, house}` (`house: true` = the stone must end in the
/// target). Pure Dart.
class SoupanaTutorial implements TutorialAdapter<SoupanaState, SoupanaAction> {
  SoupanaTutorial(this.rules, this.config);

  final SoupanaRules rules;
  final SoupanaConfig config;

  @override
  SoupanaState setup(Map<String, Object> setup) {
    final starter = Seat.fromId(setup['starter'] as String? ?? 'a');
    List<List<int>> at(String k) => [for (final p in (setup[k] as List? ?? const [])) (p as List).cast<int>()];
    final first = at(starter.id), second = at(starter.other.id);
    final stones = <Stone>[
      for (var i = 0; i < first.length; i++) Stone(2 * i, starter, first[i][0], first[i][1]),
      for (var i = 0; i < second.length; i++) Stone(2 * i + 1, starter.other, second[i][0], second[i][1]),
    ]..sort((x, y) => x.id.compareTo(y.id));
    return SoupanaState(
      config: config,
      round: 1,
      thrown: setup['thrown'] as int? ?? stones.length,
      starter: starter,
      stones: List.unmodifiable(stones),
      ptsA: 0,
      ptsB: 0,
      ends: const [],
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  SoupanaAction demo(Map<String, Object> demo, SoupanaState s) =>
      SoupanaAction(Seat.fromId(demo['by'] as String), demo['angle'] as int, demo['power'] as int);

  @override
  bool matches(Map<String, Object> expect, SoupanaAction action, SoupanaState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['house'] == true) {
      final mine = rules.throwOf(s, action).stones.where((st) => st.id == s.thrown).firstOrNull;
      if (mine == null || !inHouse(s.config, mine)) return false;
    }
    return true;
  }

  /// The rules' sample of throws, but any legal throw counts as contained: a child's throw is continuous.
  @override
  List<SoupanaAction> legal(SoupanaState s) => s.over
      ? const []
      : _Throws(rules.legalActions(s, s.turn), (a) => a.by != null && rules.isLegal(s, a.by!, a));

  @override
  SoupanaState apply(SoupanaState s, SoupanaAction action) => rules.apply(s, action);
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
