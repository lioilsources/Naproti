import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/postreh/tutorial.yaml: setup `{order, middle, a, b, deck}` (card numbers of the deck of that
/// order), demo `{by, tap: match|wrong}`, expect `{by, tap}`. Simultaneous play: the player is seat A and the
/// guide's seat waits, so `legal` lists only seat A's taps. Pure Dart.
class PostrehTutorial implements TutorialAdapter<PostrehState, PostrehAction> {
  PostrehTutorial(this.rules, this.config);

  final PostrehRules rules;

  /// The game's config; a step's `order` replaces its order.
  final PostrehConfig config;

  @override
  PostrehState setup(Map<String, Object> setup) {
    final c = PostrehConfig(
      order: setup['order'] as int? ?? config.order,
      freezeTicks: config.freezeTicks,
      showTicks: config.showTicks,
      aiErrorPct: config.aiErrorPct,
      starPct: config.starPct,
      streak: config.streak,
    );
    return PostrehState(
      config: c,
      deck: List.unmodifiable((setup['deck'] as List? ?? const []).cast<int>()),
      middle: setup['middle'] as int,
      cardA: setup['a'] as int,
      cardB: setup['b'] as int,
      scoreA: 0,
      scoreB: 0,
      tick: 0,
      frozenA: 0,
      frozenB: 0,
      pause: 0,
      lastSeat: null,
      lastSymbol: -1,
      streakSeat: null,
      streakN: 0,
      over: false,
      look: 0x5EED,
      rng: 0,
    );
  }

  /// The tap of [by]: the shared symbol (`match`) or the lowest other one (`wrong`).
  int _symbol(PostrehState s, Seat by, String tap) {
    final right = rules.answer(s, by);
    if (tap == 'match') return right;
    return rules.symbolsOf(s, s.cardOf(by)).firstWhere((sym) => sym != right);
  }

  @override
  PostrehAction demo(Map<String, Object> demo, PostrehState s) {
    final by = Seat.fromId(demo['by'] as String);
    return PostrehAction.tap(by, _symbol(s, by, demo['tap'] as String? ?? 'match'));
  }

  @override
  bool matches(Map<String, Object> expect, PostrehAction action, PostrehState s) {
    if (action.op != PostrehOp.tap) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    final tap = expect['tap'];
    if (tap == 'match' && action.symbol != rules.answer(s, action.by!)) return false;
    if (tap == 'wrong' && action.symbol == rules.answer(s, action.by!)) return false;
    return true;
  }

  @override
  List<PostrehAction> legal(PostrehState s) => rules.legalActions(s, Seat.a);

  @override
  PostrehState apply(PostrehState s, PostrehAction action) => rules.apply(s, action);
}
