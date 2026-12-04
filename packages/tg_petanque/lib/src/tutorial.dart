import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'field.dart';
import 'rules.dart';

/// Reads content/games/petanque/tutorial.yaml over the real rules (specs/games/petanque.md "Průvodce").
/// setup `{jack: [x, y], a: [[x, y]], b: [[x, y]], turn}` (u, seat A's frame; balls in throw order a's then b's,
/// the round's starter = `turn`), demo `{by, angle, power}`, expect `{by, point}` (`point: true` = after the throw
/// the seat holds the point). Pure Dart.
class PetanqueTutorial implements TutorialAdapter<PetanqueState, PetanqueAction> {
  PetanqueTutorial(this.rules, this.config);

  final PetanqueRules rules;
  final PetanqueConfig config;

  @override
  PetanqueState setup(Map<String, Object> setup) {
    final turn = Seat.fromId(setup['turn'] as String? ?? 'a');
    final j = (setup['jack'] as List? ?? [config.fieldW ~/ 2, config.fieldH ~/ 2]).cast<int>();
    List<PBall> at(Seat s) => [
      for (final p in (setup[s.id] as List? ?? const [])) PBall(s, (p as List)[0] as int, p[1] as int),
    ];
    return PetanqueState(
      config: config,
      jack: (x: j[0], y: j[1]),
      balls: List.unmodifiable([...at(Seat.a), ...at(Seat.b)]),
      turn: turn,
      starter: turn,
      round: 1,
      scoreA: 0,
      scoreB: 0,
      throws: 0,
      lastRound: null,
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  PetanqueAction demo(Map<String, Object> demo, PetanqueState s) =>
      PetanqueAction(Seat.fromId(demo['by'] as String), demo['angle'] as int, demo['power'] as int);

  @override
  bool matches(Map<String, Object> expect, PetanqueAction action, PetanqueState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['point'] == true) {
      final out = simulateThrow(s.config, s.jack, s.balls, by, action.angle, action.power);
      if (holder(s.config, out.balls, out.jack) != by) return false;
    }
    return true;
  }

  /// The rules' sample of throws, but any legal throw counts as contained: a child's throw is continuous.
  @override
  List<PetanqueAction> legal(PetanqueState s) => s.over
      ? const []
      : _Throws(rules.legalActions(s, s.turn), (a) => a.by != null && rules.isLegal(s, a.by!, a));

  @override
  PetanqueState apply(PetanqueState s, PetanqueAction action) => rules.apply(s, action);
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
