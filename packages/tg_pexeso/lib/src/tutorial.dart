import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/pexeso/tutorial.yaml: setup `{cols, rows, cards, taken, open, seen, turn}`, demo `{by, card}`,
/// expect `{by, card, pair}` (any subset; `pair: true` = the second flip finds the pair). Pure Dart.
class PexesoTutorial implements TutorialAdapter<PexesoState, PexesoAction> {
  PexesoTutorial(this.rules, this.config);

  final PexesoRules rules;

  /// The game's config; a step's `cols` and `rows` replace its size, the AI numbers stay.
  final PexesoConfig config;

  static List<int> _ints(Object? v) => v == null ? const [] : (v as List).cast<int>();

  @override
  PexesoState setup(Map<String, Object> setup) {
    final cards = _ints(setup['cards']);
    final c = PexesoConfig(
      cols: setup['cols'] as int? ?? config.cols,
      rows: setup['rows'] as int? ?? config.rows,
      aiMemory: config.aiMemory,
      aiRecallPct: config.aiRecallPct,
    );
    final taken = <Seat?>[
      for (final t in (setup['taken'] as List?)?.cast<String>() ?? List.filled(cards.length, ''))
        t == '' ? null : Seat.fromId(t),
    ];
    final open = _ints(setup['open']);
    return PexesoState(
      config: c,
      cards: List.unmodifiable(cards),
      taken: taken,
      open: open,
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      pairsA: taken.where((t) => t == Seat.a).length ~/ 2,
      pairsB: taken.where((t) => t == Seat.b).length ~/ 2,
      run: 0,
      flips: 0,
      seen: setup['seen'] == null ? open : _ints(setup['seen']),
      over: false,
      winner: null,
      rng: 0,
    );
  }

  @override
  PexesoAction demo(Map<String, Object> demo, PexesoState s) =>
      PexesoAction(Seat.fromId(demo['by'] as String), demo['card'] as int);

  @override
  bool matches(Map<String, Object> expect, PexesoAction action, PexesoState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['card'] != null && expect['card'] != action.card) return false;
    if (expect['pair'] == true && !(s.secondFlip && s.cards[s.open.single] == s.cards[action.card])) return false;
    return true;
  }

  @override
  List<PexesoAction> legal(PexesoState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  PexesoState apply(PexesoState s, PexesoAction action) => rules.apply(s, action);
}
