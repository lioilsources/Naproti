import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/kdodriv/tutorial.yaml over the real rules on a frozen round (no ticks run): setup
/// `{kind: wake|find|count, phase: ready|go, grid, target, count, options, look}` (the challenge both halves see;
/// `phase` defaults to `go`), demo `{by, pick}`, expect `{by, pick, right}` (any subset; `right: true` is the
/// right pick of a shown challenge). Pure Dart.
class KdodrivTutorial implements TutorialAdapter<KdodrivState, KdodrivAction> {
  KdodrivTutorial(this.rules, this.config);

  final KdodrivRules rules;
  final KdodrivConfig config;

  @override
  KdodrivState setup(Map<String, Object> setup) {
    final kind = kdodrivKinds.indexOf(setup['kind'] as String);
    final ready = setup['phase'] == 'ready';
    List<int> ints(String k) => List.unmodifiable(((setup[k] as List?) ?? const []).cast<int>());
    return KdodrivState(
      config: config,
      round: 1,
      extra: 0,
      kind: kind,
      phase: ready ? 0 : 1,
      left: ready ? config.waitMax : config.goTicks,
      grid: ints('grid'),
      target: (setup['target'] as int?) ?? -1,
      count: (setup['count'] as int?) ?? -1,
      options: ints('options'),
      look: (setup['look'] as int?) ?? 1,
      scoreA: 0,
      scoreB: 0,
      lastSeat: null,
      lastPick: -1,
      outcome: 'none',
      tick: 0,
      over: false,
      rng: 1,
    );
  }

  @override
  KdodrivAction demo(Map<String, Object> demo, KdodrivState s) =>
      KdodrivAction.tap(Seat.fromId(demo['by'] as String), demo['pick'] as int);

  @override
  bool matches(Map<String, Object> expect, KdodrivAction action, KdodrivState s) {
    if (action.op != KdodrivOp.tap) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['pick'] != null && expect['pick'] != action.pick) return false;
    if (expect['right'] == true && !(s.seesGo(action.by!) && action.pick == s.answer)) return false;
    return true;
  }

  @override
  List<KdodrivAction> legal(KdodrivState s) => [for (final seat in Seat.values) ...rules.legalActions(s, seat)];

  @override
  KdodrivState apply(KdodrivState s, KdodrivAction action) => rules.apply(s, action);
}
