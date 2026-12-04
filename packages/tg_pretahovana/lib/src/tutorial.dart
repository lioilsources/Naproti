import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/pretahovana/tutorial.yaml over the real rules: setup `{rope}` (where the ribbon is) or
/// `{toLine: k}` (k pulls of seat A before A's line), demo `{by}`, expect `{by}`. A tap is applied together with the
/// ticks to the end of its window, so the rope moves at once on the frozen table. Pure Dart.
class PretahovanaTutorial implements TutorialAdapter<PretahovanaState, PretahovanaAction> {
  PretahovanaTutorial(this.rules, this.config);

  final PretahovanaRules rules;
  final PretahovanaConfig config;

  @override
  PretahovanaState setup(Map<String, Object> setup) {
    final toLine = setup['toLine'] as int?;
    final rope = toLine != null ? config.goal - toLine * config.pullOf(Seat.a) : (setup['rope'] as int?) ?? 0;
    return PretahovanaState(
      config: config,
      rope: rope,
      tapsA: 0,
      tapsB: 0,
      pullsA: 0,
      pullsB: 0,
      worstA: 0,
      worstB: 0,
      tick: 0,
      over: false,
    );
  }

  @override
  PretahovanaAction demo(Map<String, Object> demo, PretahovanaState s) =>
      PretahovanaAction.tap(Seat.fromId(demo['by'] as String));

  @override
  bool matches(Map<String, Object> expect, PretahovanaAction action, PretahovanaState s) =>
      action.op == PretahovanaOp.tap && (expect['by'] == null || expect['by'] == action.by!.id);

  @override
  List<PretahovanaAction> legal(PretahovanaState s) => [for (final seat in Seat.values) ...rules.legalActions(s, seat)];

  /// The tap, then the ticks to the end of its window.
  @override
  PretahovanaState apply(PretahovanaState s, PretahovanaAction action) {
    final tapped = rules.apply(s, action);
    final w = config.windowTicks;
    return rules.apply(tapped, PretahovanaAction.tick(w - tapped.tick % w));
  }
}
