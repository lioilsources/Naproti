import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/petr/tutorial.yaml: setup `{a, b, turn, knows}` (hands as picture ids, 8 = Black Peter;
/// `knows` the seat that knows where Peter is), demo `{by, op: draw|shuffle, card}`, expect `{by, op, card, peter}`
/// (any subset; `peter: false` = a draw that misses Peter). Both seats' moves are listed (a seat may shuffle while
/// the other is to move). Pure Dart.
class PetrTutorial implements TutorialAdapter<PetrState, PetrAction> {
  PetrTutorial(this.rules, this.config);

  final PetrRules rules;
  final PetrConfig config;

  @override
  PetrState setup(Map<String, Object> setup) {
    final knows = setup['knows'] as String?;
    return PetrState(
      config: config,
      handA: List.unmodifiable((setup['a'] as List).cast<int>()),
      handB: List.unmodifiable((setup['b'] as List).cast<int>()),
      discardsA: const [],
      discardsB: const [],
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      draws: 0,
      shuffledA: false,
      shuffledB: false,
      knows: knows == null || knows == '' ? null : Seat.fromId(knows),
      over: false,
      winner: null,
      rng: 1,
    );
  }

  @override
  PetrAction demo(Map<String, Object> demo, PetrState s) {
    final by = Seat.fromId(demo['by'] as String);
    return demo['op'] == 'shuffle' ? PetrAction.shuffle(by) : PetrAction.draw(by, demo['card'] as int);
  }

  @override
  bool matches(Map<String, Object> expect, PetrAction action, PetrState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    if (expect['card'] != null && expect['card'] != action.card) return false;
    final peter = expect['peter'];
    if (peter != null) {
      if (action.op != PetrOp.draw) return false;
      if ((s.hand(s.holder)[action.card] == petrPeter) != peter) return false;
    }
    return true;
  }

  @override
  List<PetrAction> legal(PetrState s) => [for (final seat in Seat.values) ...rules.legalActions(s, seat)];

  @override
  PetrState apply(PetrState s, PetrAction action) => rules.apply(s, action);
}
