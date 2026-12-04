import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Reads content/games/rybky/tutorial.yaml over the real rules on a still pond (no ticks run): setup
/// `{fish: [{size, x, y}]}` (pond units of seat A's frame, ids in list order), demo `{by, fish}` (a cast at the
/// centre of that fish), expect `{by, catch, size}` (any subset: `catch: true` hooks a fish, `size` its size).
/// Both lines are in the water. Pure Dart.
class RybkyTutorial implements TutorialAdapter<RybkyState, RybkyAction> {
  RybkyTutorial(this.rules, this.config);

  final RybkyRules rules;
  final RybkyConfig config;

  @override
  RybkyState setup(Map<String, Object> setup) {
    final list = (setup['fish'] as List?) ?? const [];
    final fish = <Fish>[
      for (var i = 0; i < list.length; i++)
        Fish(
          id: i,
          size: (list[i] as Map)['size'] as int,
          x: (list[i] as Map)['x'] as int,
          y: (list[i] as Map)['y'] as int,
          vx: 0,
          vy: 0,
        ),
    ];
    return RybkyState(
      config: config,
      tick: 0,
      fish: List.unmodifiable(fish),
      nextId: fish.length,
      nextSpawn: config.spawnEvery,
      scoreA: 0,
      scoreB: 0,
      caughtA: 0,
      caughtB: 0,
      readyA: 0,
      readyB: 0,
      over: false,
      rng: 1,
    );
  }

  @override
  RybkyAction demo(Map<String, Object> demo, RybkyState s) {
    final f = s.fish.firstWhere((f) => f.id == demo['fish']);
    return RybkyAction.cast(Seat.fromId(demo['by'] as String), f.x, f.y);
  }

  @override
  bool matches(Map<String, Object> expect, RybkyAction action, RybkyState s) {
    if (action.op != RybkyOp.cast) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    final hooked = rules.hooked(s, action.by!, action.x, action.y);
    if (expect['catch'] == true && hooked == null) return false;
    if (expect['size'] != null && hooked?.size != expect['size']) return false;
    return true;
  }

  /// A cast at the centre of every fish each seat may catch.
  @override
  List<RybkyAction> legal(RybkyState s) => [for (final seat in Seat.values) ...rules.legalActions(s, seat)];

  @override
  RybkyState apply(RybkyState s, RybkyAction action) => rules.apply(s, action);
}
