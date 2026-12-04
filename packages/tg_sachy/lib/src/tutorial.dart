import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/sachy/tutorial.yaml over the real rules (specs/games/sachy.md "Průvodce"), full 8 × 8 board.
/// setup `{fen}`: the board part of a FEN (rows from seat B's side, `/` between rows, digits = empty squares), seat A
/// (white) to move; demo `{by, from, to}`; expect `{by, from, to, piece}` (any subset). Squares are written as in
/// chess (`e2`), `piece` is the letter of the moving piece (`B` = seat A's bishop).
class SachyTutorial implements TutorialAdapter<SachyState, SachyAction> {
  SachyTutorial(this.rules, this.config) : assert(!config.junior);

  final SachyRules rules;
  final SachyConfig config;

  /// Square index of `e2` and the like on the full board.
  static int square(String name) => (8 - int.parse(name.substring(1))) * 8 + name.codeUnitAt(0) - 'a'.codeUnitAt(0);

  /// The 64-character board of a FEN board part.
  static String board(String fen) {
    final sb = StringBuffer();
    for (final ch in fen.split('')) {
      if (ch == '/') continue;
      final n = int.tryParse(ch);
      sb.write(n == null ? ch : '.' * n);
    }
    return sb.toString();
  }

  @override
  SachyState setup(Map<String, Object> setup) =>
      rules.init({...config.toJson(), 'start': board(setup['fen'] as String)}, 0);

  @override
  SachyAction demo(Map<String, Object> demo, SachyState s) =>
      SachyAction(Seat.fromId(demo['by'] as String), square(demo['from'] as String), square(demo['to'] as String));

  @override
  bool matches(Map<String, Object> expect, SachyAction action, SachyState s) {
    final by = action.by;
    if (by == null) return false;
    if (expect['by'] != null && expect['by'] != by.id) return false;
    if (expect['from'] != null && square(expect['from'] as String) != action.from) return false;
    if (expect['to'] != null && square(expect['to'] as String) != action.to) return false;
    if (expect['piece'] != null && s.board[action.from] != expect['piece']) return false;
    return true;
  }

  @override
  List<SachyAction> legal(SachyState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  SachyState apply(SachyState s, SachyAction action) => rules.apply(s, action);
}
