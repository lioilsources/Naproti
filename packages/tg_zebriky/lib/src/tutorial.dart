import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/zebriky/tutorial.yaml: setup `{pos: [A, B], turn, face, layout}`, demo and expect `{by}`.
/// The roll stays the real rules' roll: the setup picks the PRNG state whose next roll is `face` (1–4, so it holds
/// for d4, d6 and d8), which makes every step deterministic. `layout` indexes the config layouts (0 = `layout_1`).
/// Pure Dart.
class ZebrikyTutorial implements TutorialAdapter<ZebrikyState, ZebrikyAction> {
  ZebrikyTutorial(this.rules, this.config);

  final ZebrikyRules rules;
  final ZebrikyConfig config;

  /// The first PRNG state from 1 up whose roll with [faces] gives [face].
  static int rngFor(int face, int faces) {
    for (var x = 1; ; x++) {
      if (1 + Prng(x).nextInt(faces) == face) return x;
    }
  }

  @override
  ZebrikyState setup(Map<String, Object> setup) {
    final pos = (setup['pos'] as List? ?? const [0, 0]).cast<int>();
    final face = setup['face'] as int? ?? 1;
    if (face < 1 || face > config.faces) throw ArgumentError.value(face, 'face', 'not on a d${config.faces}');
    return ZebrikyState(
      config: config,
      pos: List.unmodifiable(pos),
      turn: Seat.fromId(setup['turn'] as String? ?? 'a'),
      plies: 0,
      last: 0,
      layout: setup['layout'] as int? ?? 0,
      over: false,
      winner: null,
      rng: rngFor(face, config.faces),
    );
  }

  @override
  ZebrikyAction demo(Map<String, Object> demo, ZebrikyState s) => ZebrikyAction.roll(Seat.fromId(demo['by'] as String));

  @override
  bool matches(Map<String, Object> expect, ZebrikyAction action, ZebrikyState s) {
    if (action.by == null) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  @override
  List<ZebrikyAction> legal(ZebrikyState s) => s.over ? const [] : rules.legalActions(s, s.turn);

  @override
  ZebrikyState apply(ZebrikyState s, ZebrikyAction action) => rules.apply(s, action);
}
