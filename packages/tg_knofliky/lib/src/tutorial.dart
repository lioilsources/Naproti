import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'pitch.dart';
import 'rules.dart';

/// Reads content/games/knofliky/tutorial.yaml over the real rules (specs/games/knofliky.md "Průvodce").
/// setup `{a: [[x, y] ×3], b: [[x, y] ×3], ball: [x, y], turn}` (u, A's frame; a missing part stays at kickoff),
/// demo `{by, piece, angle, power}`, expect `{by, hit}` (`hit: ball` = the flick must move the ball). Pure Dart.
class KnoflikyTutorial implements TutorialAdapter<KnoflikyState, KnoflikyAction> {
  KnoflikyTutorial(this.rules, this.config);

  final KnoflikyRules rules;
  final KnoflikyConfig config;

  @override
  KnoflikyState setup(Map<String, Object> setup) {
    final k = config.kickoff;
    List<P> buttons(String key, int from) {
      final l = setup[key] as List?;
      if (l == null) return k.sublist(from, from + 3);
      return [for (final p in l) P((p as List)[0] as int, p[1] as int)];
    }

    final ball = setup['ball'] as List?;
    return KnoflikyState(
      config: config,
      bodies: List.unmodifiable([
        ...buttons('a', 0),
        ...buttons('b', 3),
        ball == null ? k[ballIndex] : P(ball[0] as int, ball[1] as int),
      ]),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      goalsA: 0,
      goalsB: 0,
      flicks: 0,
      goal: '',
      over: false,
      winner: null,
    );
  }

  @override
  KnoflikyAction demo(Map<String, Object> demo, KnoflikyState s) => KnoflikyAction(
    Seat.fromId(demo['by'] as String),
    demo['piece'] as int,
    demo['angle'] as int,
    demo['power'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, KnoflikyAction action, KnoflikyState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['hit'] == 'ball') {
      final o = rules.flick(s, action);
      if (o.into == '' && o.bodies[ballIndex] == s.ball) return false;
    }
    return true;
  }

  /// The rules' sample of flicks, but any legal flick counts as contained: a child's flick is continuous.
  @override
  List<KnoflikyAction> legal(KnoflikyState s) => s.over
      ? const []
      : _Flicks(rules.legalActions(s, s.turn), (a) => a.by != null && rules.isLegal(s, a.by!, a));

  @override
  KnoflikyState apply(KnoflikyState s, KnoflikyAction action) => rules.apply(s, action);
}

/// A sample of continuous actions whose [contains] asks the rules (`isLegal`) instead of the sample.
class _Flicks<A> extends ListBase<A> {
  _Flicks(this._sample, this._legal);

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
