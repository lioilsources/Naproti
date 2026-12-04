import 'package:guide_kit/guide_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// Reads content/games/hokej/tutorial.yaml (realtime: show, try, praise with the clock stopped between steps).
/// setup `{puck: [x, y, vx, vy], a: [x, y], b: [x, y], ticks}`; a move is one of a few targets for a seat's mallet:
/// `puck` (onto the puck, clipped to the seat's half), `goal` (in front of its own goal), `left`, `right`.
/// demo and expect `{by, at}`. Applying a move plays it and then `ticks` clock ticks. Pure Dart.
class HokejTutorial implements TutorialAdapter<HokejV2State, HokejV2Action> {
  HokejTutorial(this.table, this.config);

  final HokejTable table;
  final HokejV2Config config;

  /// Clock ticks after a move of the current step (setup `ticks`).
  int ticks = 1;

  @override
  HokejV2State setup(Map<String, Object> setup) {
    final c = config.base;
    final puck = (setup['puck'] as List).cast<int>();
    final a = (setup['a'] as List?)?.cast<int>() ?? [c.w ~/ 2, c.homeY];
    final b = (setup['b'] as List?)?.cast<int>() ?? [c.w ~/ 2, c.h - c.homeY];
    ticks = setup['ticks'] as int? ?? 1;
    return HokejV2State(
      config: config,
      tick: 0,
      puck: Puck(puck[0], puck[1], puck.length > 2 ? puck[2] : 0, puck.length > 3 ? puck[3] : 0),
      a: Mallet(a[0], a[1], a[0], a[1]),
      b: Mallet(b[0], b[1], b[0], b[1]),
      goalsA: 0,
      goalsB: 0,
      pause: 0,
      over: false,
    );
  }

  /// The point a seat's mallet heads for, by target name (in rules coordinates, A at the bottom).
  ({int x, int y}) target(HokejV2State s, Seat seat, String at) {
    final c = config.base;
    final home = seat == Seat.a ? c.homeY : c.h - c.homeY;
    final p = switch (at) {
      'puck' => (x: s.puck.x, y: s.puck.y),
      'left' => (x: 0, y: home),
      'right' => (x: c.w, y: home),
      _ => (x: c.w ~/ 2, y: home),
    };
    return c.clipHalf(p.x, p.y, top: seat == Seat.b);
  }

  static const targets = ['puck', 'goal', 'left', 'right'];

  @override
  HokejV2Action demo(Map<String, Object> demo, HokejV2State s) {
    final seat = Seat.fromId(demo['by'] as String);
    final t = target(s, seat, demo['at'] as String);
    return HokejV2Action.move(seat, t.x, t.y);
  }

  @override
  bool matches(Map<String, Object> expect, HokejV2Action action, HokejV2State s) {
    if (action.by == null) return false;
    if (expect['by'] != null && expect['by'] != action.by!.id) return false;
    final at = expect['at'] as String?;
    if (at == null) return true;
    final t = target(s, action.by!, at);
    return action.x == t.x && action.y == t.y;
  }

  /// A few targets per seat: the frozen table has no continuous input.
  @override
  List<HokejV2Action> legal(HokejV2State s) => s.over
      ? const []
      : [
          for (final seat in Seat.values)
            for (final t in {for (final at in targets) target(s, seat, at)}) HokejV2Action.move(seat, t.x, t.y),
        ];

  @override
  HokejV2State apply(HokejV2State s, HokejV2Action action) {
    final moved = table.apply(s, action);
    return moved.over ? moved : table.apply(moved, HokejV2Action.tick(ticks));
  }
}
