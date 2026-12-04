import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'table_rules.dart';
import 'table_state.dart';

/// Reads content/games/had/tutorial.yaml over the real two-snake rules: setup `{a, dir, food}` (snake A head first
/// as `[x, y]` cells, its direction, the food cell; snake B stays at its start), demo `{by, dir}`, expect
/// `{by, dir, dirs}` (any subset; `dirs` lists the accepted directions). A turn is applied together with the
/// ticks until snake A takes its next step, so every move shows on the frozen field. Pure Dart.
class HadTutorial implements TutorialAdapter<HadV2State, HadV2Action> {
  HadTutorial(this.rules, this.config);

  final HadTable rules;
  final HadV2Config config;

  @override
  HadV2State setup(Map<String, Object> setup) {
    final s = rules.start(config, 1);
    final dir = setup['dir'] as int;
    final body = [for (final c in (setup['a'] as List).cast<List>()) (c[0] as int, c[1] as int)];
    final food = (setup['food'] as List).cast<int>();
    return HadV2State(
      config: config,
      a: Snake(
        body: List.unmodifiable(body),
        dir: dir,
        next: dir,
        t: 0,
        interval: s.a.interval,
        score: 0,
        eaten: 0,
        crash: false,
      ),
      b: s.b,
      food: (food[0], food[1]),
      over: false,
      rng: s.rng,
    );
  }

  @override
  HadV2Action demo(Map<String, Object> demo, HadV2State s) =>
      HadV2Action.turn(Seat.fromId(demo['by'] as String), demo['dir'] as int);

  @override
  bool matches(Map<String, Object> expect, HadV2Action action, HadV2State s) {
    if (action.op != HadOp.turn) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    if (expect['dir'] != null && expect['dir'] != action.dir) return false;
    final dirs = expect['dirs'] as List?;
    if (dirs != null && !dirs.contains(action.dir)) return false;
    return true;
  }

  /// Every turn of every snake but the reversal (which the rules ignore).
  @override
  List<HadV2Action> legal(HadV2State s) => s.over
      ? const []
      : [
          for (final seat in Seat.values)
            if (s.snake(seat) case final m?)
              for (var d = 0; d < 4; d++)
                if (d != (m.dir + 2) % 4) HadV2Action.turn(seat, d),
        ];

  /// The turn, then the ticks until the turning snake steps.
  @override
  HadV2State apply(HadV2State s, HadV2Action action) {
    final turned = rules.apply(s, action);
    final m = turned.snake(action.by!)!;
    final n = config.stepTicks(action.by!, m.interval) - m.t;
    return turned.over || n < 1 ? turned : rules.apply(turned, HadV2Action.tick(n));
  }
}
