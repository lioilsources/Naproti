import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/kvarteto/tutorial.yaml: setup `{quartets, a, b, stock, turn}` (card = 4 × quartet + member,
/// `stock` top card last), demo `{by, card}`, expect `{by, card, quartet}` (any subset). Pure Dart.
class KvartetoTutorial implements TutorialAdapter<KvartetoState, KvartetoAction> {
  KvartetoTutorial(this.rules, this.config);

  final KvartetoRules rules;

  /// The game's config; a step's `quartets` replaces the number of quartets.
  final KvartetoConfig config;

  static List<int> _sorted(Object? v) => List.unmodifiable((v as List? ?? const []).cast<int>().toList()..sort());

  @override
  KvartetoState setup(Map<String, Object> setup) => KvartetoState(
    config: KvartetoConfig(
      quartets: setup['quartets'] as int? ?? config.quartets,
      hand: config.hand,
      aiErrorPct: config.aiErrorPct,
      aiMemory: config.aiMemory,
      star3Margin: config.star3Margin,
    ),
    handA: _sorted(setup['a']),
    handB: _sorted(setup['b']),
    stock: List.unmodifiable((setup['stock'] as List? ?? const []).cast<int>()),
    laidA: const [],
    laidB: const [],
    turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
    run: 0,
    asks: const [],
    over: false,
    winner: null,
    rng: 0,
  );

  @override
  KvartetoAction demo(Map<String, Object> demo, KvartetoState s) =>
      KvartetoAction(Seat.fromId(demo['by'] as String), demo['card'] as int);

  @override
  bool matches(Map<String, Object> expect, KvartetoAction action, KvartetoState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['card'] != null && expect['card'] != action.card) return false;
    if (expect['quartet'] != null && expect['quartet'] != quartetOf(action.card)) return false;
    return true;
  }

  @override
  List<KvartetoAction> legal(KvartetoState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  KvartetoState apply(KvartetoState s, KvartetoAction action) => rules.apply(s, action);
}
