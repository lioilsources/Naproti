import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'model.dart';
import 'rules.dart';

/// Reads content/games/pinkani/tutorial.yaml (realtime: show, try, praise with the clock stopped between steps).
/// setup `{ball: [x, y, vx, vy], a, b, ticks}` (paddle centres; the ball flies, no pause); a move is one of a few
/// targets for seat A's or B's paddle: `ball` (where the ball lands on its line), `left`, `middle`, `right`.
/// demo and expect `{by, at}`. Applying a move plays it and then `ticks` clock ticks. Pure Dart.
class PinkaniTutorial implements TutorialAdapter<PinkaniState, PinkaniAction> {
  PinkaniTutorial(this.rules, this.config);

  final PinkaniRules rules;
  final PinkaniConfig config;

  /// Clock ticks after a move of the current step (setup `ticks`).
  int ticks = 1;

  @override
  PinkaniState setup(Map<String, Object> setup) {
    final ball = (setup['ball'] as List).cast<int>();
    ticks = setup['ticks'] as int? ?? 1;
    final a = setup['a'] as int? ?? config.w ~/ 2, b = setup['b'] as int? ?? config.w ~/ 2;
    return PinkaniState(
      config: config,
      tick: 0,
      ball: PinkaniBall(ball[0], ball[1], ball[2], ball[3]),
      a: PinkaniPaddle(a, a),
      b: PinkaniPaddle(b, b),
      scoreA: 0,
      scoreB: 0,
      speed: config.speedStart,
      hits: 0,
      serves: 0,
      pause: 0,
      over: false,
      rng: 1,
    );
  }

  /// The x a seat's paddle aims at for a target name.
  int targetX(PinkaniState s, Seat seat, String at) => switch (at) {
    'ball' => config.clipPaddle(rules.landing(s, seat) ?? config.w ~/ 2, seat),
    'left' => config.clipPaddle(0, seat),
    'right' => config.clipPaddle(config.w, seat),
    _ => config.clipPaddle(config.w ~/ 2, seat),
  };

  static const targets = ['ball', 'left', 'middle', 'right'];

  @override
  PinkaniAction demo(Map<String, Object> demo, PinkaniState s) {
    final seat = Seat.fromId(demo['by'] as String);
    return PinkaniAction.move(seat, targetX(s, seat, demo['at'] as String));
  }

  @override
  bool matches(Map<String, Object> expect, PinkaniAction action, PinkaniState s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    final at = expect['at'] as String?;
    return at == null || action.x == targetX(s, action.by!, at);
  }

  /// A few targets per seat: the frozen table has no continuous input.
  @override
  List<PinkaniAction> legal(PinkaniState s) => s.over
      ? const []
      : [
          for (final seat in Seat.values)
            for (final x in {for (final at in targets) targetX(s, seat, at)}) PinkaniAction.move(seat, x),
        ];

  @override
  PinkaniState apply(PinkaniState s, PinkaniAction action) {
    final moved = rules.apply(s, action);
    return moved.over ? moved : rules.apply(moved, PinkaniAction.tick(ticks));
  }
}
