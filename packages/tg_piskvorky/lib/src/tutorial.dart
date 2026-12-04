import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial plays on the middle [tutorialSide] × [tutorialSide] cells of the game's board.
const tutorialSide = 9;

/// Reads content/games/piskvorky/tutorial.yaml over the real rules (specs/games/piskvorky.md "Průvodce"). Cells are
/// `[row, col]` of the middle 9 × 9 cells of the board (row 0 at seat B), so the same script fits 9 × 9 and 15 × 15.
/// setup `{a, b, turn}`, demo `{by, at}`, expect `{by, at, wins}` (any subset; `wins: true` = the stone wins).
/// [rules] must be started with a board of at least 9 × 9 and five in a row (not the junior variant).
class PiskvorkyTutorial implements TutorialAdapter<PiskvorkyV2State, PiskvorkyV2Action> {
  PiskvorkyTutorial(this.rules) : assert(rules.size >= tutorialSide && rules.line == gttLine);

  final PiskvorkyTable rules;

  int _cell(Object rc) {
    final p = (rc as List).cast<int>();
    final off = (rules.size - tutorialSide) ~/ 2;
    return (p[0] + off) * rules.size + p[1] + off;
  }

  @override
  PiskvorkyV2State setup(Map<String, Object> setup) {
    final b = List.filled(rules.size * rules.size, '.');
    // GTT characters: `x` seat A, `o` seat B.
    for (final rc in (setup['a'] as List?) ?? const []) {
      b[_cell(rc as Object)] = 'x';
    }
    for (final rc in (setup['b'] as List?) ?? const []) {
      b[_cell(rc as Object)] = 'o';
    }
    return PiskvorkyV2State(
      PiskvorkyState(
        board: b.join(),
        turn: (setup['turn'] as String? ?? 'a') == 'a' ? 'player' : 'ai',
        moves: b.where((ch) => ch == 'x').length, // moves of seat A so far
        over: false,
        winner: '',
        rng: 0,
      ),
    );
  }

  @override
  PiskvorkyV2Action demo(Map<String, Object> demo, PiskvorkyV2State s) =>
      PiskvorkyV2Action(Seat.fromId(demo['by'] as String), _cell(demo['at']!));

  @override
  bool matches(Map<String, Object> expect, PiskvorkyV2Action action, PiskvorkyV2State s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['at'] != null && _cell(expect['at']!) != action.cell) return false;
    if (expect['wins'] == true && rules.apply(s, action).winner != by) return false;
    return true;
  }

  @override
  List<PiskvorkyV2Action> legal(PiskvorkyV2State s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  PiskvorkyV2State apply(PiskvorkyV2State s, PiskvorkyV2Action action) => rules.apply(s, action);
}
