import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/prsi/tutorial.yaml over the vendored rules through [PrsiTable] (the rules stay untouched):
/// setup `{a, b, pile, deck, suit, turn}` (cards 0–31: suit × 8 + rank), demo `{by, op, card, suit}`, expect
/// `{by, op, card}` (any subset). The table must be started (`start` or `init`) first. Pure Dart.
class PrsiTutorial implements TutorialAdapter<PrsiV2State, PrsiV2Action> {
  PrsiTutorial(this.table);

  final PrsiTable table;

  static List<int> _ints(Object? v) => v == null ? const [] : (v as List).cast<int>();

  @override
  PrsiV2State setup(Map<String, Object> setup) {
    final pile = _ints(setup['pile']);
    final top = pile.last;
    final turn = setup['turn'] == 'b' ? 'ai' : 'player';
    return PrsiV2State(
      PrsiState(
        deck: _ints(setup['deck']),
        player: _ints(setup['a']),
        ai: _ints(setup['b']),
        pile: pile,
        suit: setup['suit'] as int? ?? suitOf(top),
        sevens: setup['sevens'] as int? ?? 0,
        ace: setup['ace'] as bool? ?? false,
        turn: turn,
        starter: 'player',
        round: 1,
        playerWins: 0,
        aiWins: 0,
        last: '',
        over: false,
        rng: 1,
      ),
    );
  }

  @override
  PrsiV2Action demo(Map<String, Object> demo, PrsiV2State s) {
    final by = Seat.fromId(demo['by'] as String);
    return switch (demo['op'] as String? ?? 'play') {
      'draw' => PrsiV2Action.draw(by),
      'stand' => PrsiV2Action.stand(by),
      _ => PrsiV2Action.play(by, demo['card'] as int, demo['suit'] as int? ?? -1),
    };
  }

  @override
  bool matches(Map<String, Object> expect, PrsiV2Action action, PrsiV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op) return false;
    if (expect['card'] != null && (!action.isPlay || expect['card'] != action.card)) return false;
    return true;
  }

  @override
  List<PrsiV2Action> legal(PrsiV2State s) => s.over ? const [] : table.legalActions(s, s.turn);

  @override
  PrsiV2State apply(PrsiV2State s, PrsiV2Action action) => table.apply(s, action);
}
