import 'dart:math' as math;

import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'rules.dart';
import 'table_state.dart';

/// specs/games/had.md, version 2: two snakes on one field, one per seat. Each snake runs GTT v1 (rules.dart) on
/// its own clock; with `seats: 1` only snake A exists and a game is exactly GTT v1. Version 3: `speedPct` slows
/// a seat's snake (fair play, 8.4). Pure Dart: no Flutter.

/// Mutable snake of one tick run.
class _M {
  _M(Snake s)
    : body = [...s.body],
      dir = s.dir,
      next = s.next,
      t = s.t,
      interval = s.interval,
      score = s.score,
      eaten = s.eaten,
      crash = s.crash;

  final List<Cell> body;
  int dir, next, t, interval, score, eaten;
  bool crash;

  Snake freeze() => Snake(
    body: List.unmodifiable(body),
    dir: dir,
    next: next,
    t: t,
    interval: interval,
    score: score,
    eaten: eaten,
    crash: crash,
  );
}

class HadTable extends TableRules<HadV2State, HadV2Action, HadV2Result> {
  @override
  String get id => 'had';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.realtime;

  @override
  HadV2State init(Map<String, Object?> config, int seed) => start(HadV2Config.fromJson(config), seed);

  HadV2State start(HadV2Config config, int seed) {
    final c = config.base;
    final interval = c.startInterval[c.level - 1];
    Snake snake(List<Cell> body, int dir) => Snake(
      body: List.unmodifiable(body),
      dir: dir,
      next: dir,
      t: 0,
      interval: interval,
      score: 0,
      eaten: 0,
      crash: false,
    );
    final Snake a;
    Snake? b;
    if (config.seats == 1) {
      final cx = c.w ~/ 2, cy = c.h ~/ 2;
      a = snake([(cx, cy), (cx, cy - 1), (cx, cy - 2)], 0);
    } else {
      final x = c.w ~/ 4;
      a = snake([(x, 2), (x, 1), (x, 0)], 0);
      b = snake([(c.w - 1 - x, c.h - 3), (c.w - 1 - x, c.h - 2), (c.w - 1 - x, c.h - 1)], 2);
    }
    final f = _food(c, [a.body, ?b?.body], Prng(seed).state);
    return HadV2State(config: config, a: a, b: b, food: f.food ?? (0, 0), over: f.food == null, rng: f.rng);
  }

  /// GTT's food rule over all bodies: free cells by rows (y from 0, x from 0), one `nextInt`; none free → null.
  ({Cell? food, int rng}) _food(HadConfig c, List<List<Cell>> bodies, int rng) {
    final taken = {
      for (final body in bodies)
        for (final p in body) p.$2 * c.w + p.$1,
    };
    final free = <Cell>[
      for (var y = 0; y < c.h; y++)
        for (var x = 0; x < c.w; x++)
          if (!taken.contains(y * c.w + x)) (x, y),
    ];
    if (free.isEmpty) return (food: null, rng: rng);
    final r = withRng(rng, (p) => p.nextInt(free.length));
    return (food: free[r.value], rng: r.rng);
  }

  @override
  Seat? toMove(HadV2State s) => null;

  @override
  List<HadV2Action> legalActions(HadV2State s, Seat seat) => const [];

  @override
  HadV2State apply(HadV2State s, HadV2Action a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case HadOp.timeout:
        return s.copyWith(over: true);
      case HadOp.turn:
        final m = s.snake(a.by!);
        if (m == null || a.dir < 0 || a.dir > 3) throw IllegalAction(id, a.toJson());
        if (a.dir == (m.dir + 2) % 4) return s;
        return a.by == Seat.a ? s.copyWith(a: m.withNext(a.dir)) : s.copyWith(b: m.withNext(a.dir));
      case HadOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        return _ticks(s, a.n);
    }
  }

  HadV2State _ticks(HadV2State s0, int n) {
    final cfg = s0.config, c = cfg.base;
    final ms = [for (final m in s0.snakes) _M(m)];
    var food = s0.food, rng = s0.rng, over = false;
    for (var k = 0; k < n && !over; k++) {
      final due = <int>[];
      for (var i = 0; i < ms.length; i++) {
        final m = ms[i];
        m.t += 1;
        if (m.t >= cfg.stepTicks(i == 0 ? Seat.a : Seat.b, m.interval)) {
          m.t = 0;
          m.dir = m.next;
          due.add(i);
        }
      }
      if (due.isEmpty) continue;
      Cell headOf(int i) {
        final h = ms[i].body.first, d = hadDirs[ms[i].dir];
        return (h.$1 + d.$1, h.$2 + d.$2);
      }

      final heads = {for (final i in due) i: headOf(i)};
      final crashed = <int>{};
      for (final i in due) {
        final h = heads[i]!;
        if (h.$1 < 0 || h.$2 < 0 || h.$1 >= c.w || h.$2 >= c.h) {
          crashed.add(i);
          continue;
        }
        final eats = h == food;
        for (var j = 0; j < ms.length; j++) {
          final body = ms[j].body;
          // The own tail moves away unless the snake eats (GTT); another snake's tail always blocks.
          final cells = j == i && !eats ? body.sublist(0, body.length - 1) : body;
          if (cells.contains(h) || (j != i && heads[j] == h)) crashed.add(i);
        }
      }
      var ate = false;
      for (final i in due) {
        final m = ms[i];
        if (crashed.contains(i)) {
          m.crash = true;
          continue;
        }
        final h = heads[i]!;
        m.body.insert(0, h);
        if (h != food) {
          m.body.removeLast();
          continue;
        }
        ate = true;
        m.score += c.foodPoints;
        m.eaten += 1;
        if (m.eaten % c.speedupEvery == 0) m.interval = math.max(m.interval - 1, c.minInterval[c.level - 1]);
      }
      if (crashed.isNotEmpty) {
        over = true;
      } else if (ate) {
        if (cfg.goal > 0 && ms.any((m) => m.eaten >= cfg.goal)) {
          over = true;
        } else {
          final f = _food(c, [for (final m in ms) m.body], rng);
          rng = f.rng;
          if (f.food == null) {
            over = true;
          } else {
            food = f.food!;
          }
        }
      }
    }
    return HadV2State(
      config: cfg,
      a: ms[0].freeze(),
      b: ms.length > 1 ? ms[1].freeze() : null,
      food: food,
      over: over,
      rng: rng,
    );
  }

  @override
  HadV2Action aiAction(HadV2State s, Seat seat, int level, Prng ai) {
    final me = s.snake(seat);
    if (s.over || me == null) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return HadV2Action.turn(seat, hadAiDir(s, seat, level, ai));
  }

  @override
  HadV2Result? result(HadV2State s) => s.over ? HadV2Result(s) : null;

  /// Per seat A then B: `scored` (detail = food eaten, cells = new head), `nearWin` one food before `goal`,
  /// `missed` (detail `crash`, cells = head) when the snake crashed; at the end `won` / `draw`.
  @override
  List<GameEvent> events(HadV2State prev, HadV2Action a, HadV2State next) {
    final out = <GameEvent>[];
    final w = next.config.base.w, goal = next.config.goal;
    for (final seat in Seat.values) {
      final p = prev.snake(seat), m = next.snake(seat);
      if (p == null || m == null) continue;
      final cell = [m.head.$2 * w + m.head.$1];
      if (m.eaten > p.eaten) {
        out.add(GameEvent(GameEventType.scored, seat: seat, cells: cell, detail: '${m.eaten}'));
        if (!next.over && goal > 0 && m.eaten == goal - 1) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
      if (m.crash && !p.crash) out.add(GameEvent(GameEventType.missed, seat: seat, cells: cell, detail: 'crash'));
    }
    if (next.over) {
      final win = result(next)!.winner;
      out.add(win == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: win));
    }
    return out;
  }

  @override
  Map<String, Object?> view(HadV2State s, Seat? seat) => s.toJson();

  @override
  HadV2Action actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const HadV2Action.timeout(),
    'clock' => HadV2Action.tick(json['n'] as int),
    final by => HadV2Action.turn(Seat.fromId(by as String), json['dir'] as int),
  };

  @override
  Map<String, Object?> actionToJson(HadV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(HadV2State s) => s.toJson();
}
