import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'model.dart';
import 'rules.dart';

/// Reads content/games/blechy/tutorial.yaml over the real rules (specs/games/blechy.md "Průvodce").
/// setup `{a: [[x, y]], b: [[x, y]], turn, seed}` (the listed counters lie on the field in mm, the rest are in hand;
/// `seed` fixes the scatter so the demos land the same every time), demo `{by, piece, x, y}`, expect `{by, bowl}`
/// (`bowl: true` = the flicked counter must land in the bowl). Pure Dart.
class BlechyTutorial implements TutorialAdapter<BlechyState, BlechyAction> {
  BlechyTutorial(this.rules, this.config);

  final BlechyRules rules;
  final BlechyConfig config;

  @override
  BlechyState setup(Map<String, Object> setup) {
    List<BlechyCounter> counters(Seat s) {
      final field = [for (final p in (setup[s.id] as List? ?? const [])) (p as List).cast<int>()];
      final hand = config.start(s);
      return List.unmodifiable([
        for (var i = 0; i < config.counters; i++)
          i < field.length
              ? BlechyCounter(CounterAt.field, field[i][0], field[i][1])
              : BlechyCounter(CounterAt.hand, hand.x, hand.y),
      ]);
    }

    return BlechyState(
      config: config,
      a: counters(Seat.a),
      b: counters(Seat.b),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      usedA: 0,
      usedB: 0,
      over: false,
      rng: Prng(setup['seed'] as int? ?? 1).state,
    );
  }

  @override
  BlechyAction demo(Map<String, Object> demo, BlechyState s) => BlechyAction(
    Seat.fromId(demo['by'] as String),
    demo['piece'] as int,
    demo['x'] as int,
    demo['y'] as int,
  );

  @override
  bool matches(Map<String, Object> expect, BlechyAction action, BlechyState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['bowl'] == true) {
      if (!rules.isLegal(s, by, action)) return false;
      if (rules.apply(s, action).of(by)[action.piece].at != CounterAt.bowl) return false;
    }
    return true;
  }

  /// The rules' sample of flicks, but any legal flick counts as contained: a child's aim is continuous.
  @override
  List<BlechyAction> legal(BlechyState s) => s.over
      ? const []
      : _Flicks(rules.legalActions(s, s.turn), (a) => a.by != null && rules.isLegal(s, a.by!, a));

  @override
  BlechyState apply(BlechyState s, BlechyAction action) => rules.apply(s, action);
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
