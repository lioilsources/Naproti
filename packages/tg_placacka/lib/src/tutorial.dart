import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/placacka/tutorial.yaml (specs/games/placacka.md "Průvodce"): setup `{a: [pictures],
/// b: [pictures], pile: [pictures], turn}` (stacks top first, the pile bottom first, flipped alternately ending with
/// the seat before `turn`); demo `{by, op: flip|slap}`; expect `{by, op}` (any subset; an expected slap needs a
/// pair on top). The player is seat A.
/// Pure Dart.
class PlacackaTutorial implements TutorialAdapter<PlacackaState, PlacackaAction> {
  PlacackaTutorial(this.rules, this.config);

  final PlacackaRules rules;
  final PlacackaConfig config;

  List<int> _ints(Object? o) => o == null ? const [] : List.unmodifiable((o as List).cast<int>());

  @override
  PlacackaState setup(Map<String, Object> setup) {
    final turn = Seat.fromId(setup['turn'] as String? ?? 'a');
    final pile = _ints(setup['pile']);
    return PlacackaState(
      config: config,
      stackA: _ints(setup['a']),
      stackB: _ints(setup['b']),
      pile: pile,
      // The top card was flipped by the seat before [turn], and so on down.
      pileBy: List.unmodifiable([
        for (var i = 0; i < pile.length; i++) (pile.length - 1 - i).isEven ? turn.other : turn,
      ]),
      turn: turn,
      takesA: 0,
      takesB: 0,
      falsesA: 0,
      falsesB: 0,
      flips: pile.length,
      over: false,
      winner: null,
      rng: 1,
    );
  }

  PlacackaAction _action(Map<String, Object> m) {
    final by = Seat.fromId(m['by'] as String);
    return m['op'] == 'slap' ? PlacackaAction.slap(by) : PlacackaAction.flip(by);
  }

  @override
  PlacackaAction demo(Map<String, Object> demo, PlacackaState s) => _action(demo);

  @override
  bool matches(Map<String, Object> expect, PlacackaAction action, PlacackaState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    // The tutorial teaches only true slaps: a slap before the pair is there does not count.
    return action.op != PlacackaOp.slap || s.match;
  }

  @override
  List<PlacackaAction> legal(PlacackaState s) => [...rules.legalActions(s, Seat.a), ...rules.legalActions(s, Seat.b)];

  @override
  PlacackaState apply(PlacackaState s, PlacackaAction action) => rules.apply(s, action);
}
