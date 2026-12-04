import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/krtek/tutorial.yaml over the real two-seat rules on a frozen board (no ticks run):
/// setup `{moles, gold, bomb}` (hole indices, the same in both halves), demo `{by, hole}`, expect `{by, hole, kind}`
/// (any subset; `kind` is what sits in the whacked hole). Pure Dart.
class KrtekTutorial implements TutorialAdapter<KrtekV2State, KrtekV2Action> {
  KrtekTutorial(this.rules, this.config);

  final KrtekTable rules;
  final KrtekV2Config config;

  @override
  KrtekV2State setup(Map<String, Object> setup) {
    final holes = List.filled(config.base.holes, MoleHole.empty);
    for (final kind in const ['mole', 'gold', 'bomb']) {
      final at = setup[kind == 'mole' ? 'moles' : kind] as List?;
      for (final i in (at ?? const []).cast<int>()) {
        holes[i] = MoleHole(kind, config.upTicks);
      }
    }
    final half = List<MoleHole>.unmodifiable(holes);
    final s = rules.start(config, 1);
    return KrtekV2State(
      config: config,
      tick: 0,
      holesA: half,
      holesB: half,
      nextSpawn: s.nextSpawn,
      scoreA: 0,
      scoreB: 0,
      hitsA: 0,
      hitsB: 0,
      missesA: 0,
      missesB: 0,
      over: false,
      rng: s.rng,
    );
  }

  @override
  KrtekV2Action demo(Map<String, Object> demo, KrtekV2State s) =>
      KrtekV2Action.hit(Seat.fromId(demo['by'] as String), demo['hole'] as int);

  @override
  bool matches(Map<String, Object> expect, KrtekV2Action action, KrtekV2State s) {
    if (action.op != KrtekOp.hit) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['hole'] != null && expect['hole'] != action.hole) return false;
    if (expect['kind'] != null && expect['kind'] != s.seen(action.by!, action.hole).kind) return false;
    return true;
  }

  @override
  List<KrtekV2Action> legal(KrtekV2State s) => [for (final seat in Seat.values) ...rules.legalActions(s, seat)];

  @override
  KrtekV2State apply(KrtekV2State s, KrtekV2Action action) => rules.apply(s, action);
}
