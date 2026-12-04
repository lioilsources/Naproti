import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/domino/tutorial.yaml (specs/games/domino.md "Průvodce"). Tiles are pairs of pips `[x, y]`:
/// setup `{a: [tiles], b: [tiles], line: [[l, r], …], boneyard: [tiles], turn}` (the line left to right, already
/// turned so neighbouring halves match); demo `{by, op: play|draw|pass, tile, end: l|r}`; expect `{by, op, tile,
/// end}` (any subset). The player is seat A. Pure Dart.
class DominoTutorial implements TutorialAdapter<DominoState, DominoAction> {
  DominoTutorial(this.rules, this.config);

  final DominoRules rules;
  final DominoConfig config;

  int _id(Object pair) {
    final p = (pair as List).cast<int>();
    return dominoId(p[0], p[1]);
  }

  List<int> _tiles(Object? o) => o == null ? <int>[] : [for (final p in o as List) _id(p)];

  @override
  DominoState setup(Map<String, Object> setup) => DominoState(
    config: config,
    hands: {Seat.a: _tiles(setup['a'])..sort(), Seat.b: _tiles(setup['b'])..sort()},
    boneyard: _tiles(setup['boneyard']),
    line: [for (final p in (setup['line'] as List? ?? const [])) ((p as List).cast<int>()[0], p.cast<int>()[1])],
    origin: 0,
    turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
    round: 0,
    wins: const {Seat.a: 0, Seat.b: 0},
    lacks: const {Seat.a: 0, Seat.b: 0},
    plays: 0,
    lastRound: null,
    over: false,
    winner: null,
    rng: 1,
  );

  @override
  DominoAction demo(Map<String, Object> demo, DominoState s) {
    final by = Seat.fromId(demo['by'] as String);
    return switch (demo['op']) {
      'draw' => DominoAction.draw(by),
      'pass' => DominoAction.pass(by),
      _ => DominoAction.play(by, _id(demo['tile']!), demo['end'] != 'l'),
    };
  }

  @override
  bool matches(Map<String, Object> expect, DominoAction action, DominoState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['op'] != null && expect['op'] != action.op.name) return false;
    if (expect['tile'] != null && (action.op != DominoOp.play || _id(expect['tile']!) != action.tile)) return false;
    if (expect['end'] != null && (action.op != DominoOp.play || (expect['end'] == 'r') != action.right)) return false;
    return true;
  }

  @override
  List<DominoAction> legal(DominoState s) => rules.legalActions(s, s.turn);

  @override
  DominoState apply(DominoState s, DominoAction action) => rules.apply(s, action);
}
