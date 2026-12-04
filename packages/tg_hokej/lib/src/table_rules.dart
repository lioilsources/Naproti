import 'package:mg_physics/mg_physics.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/hokej.md, version 4: two equal seats. Both mallets follow seat actions; GTT's automaton is
/// `aiAction`, not part of the tick. The tick physics is GTT v2 (rules.dart) otherwise; version 4 gives each seat
/// its own mallet radius (fair play). Pure Dart: no Flutter.

class HokejV2Config {
  HokejV2Config(this.base, {required this.speedA, required this.speedB, int? malletA, int? malletB})
    : malletA = malletA ?? base.malletR,
      malletB = malletB ?? base.malletR;

  factory HokejV2Config.fromJson(Map<String, Object?> j) => HokejV2Config(
    HokejConfig.fromJson({'level': 1, ...j}),
    speedA: j['speedA'] as int,
    speedB: j['speedB'] as int,
    malletA: j['malletA'] as int?,
    malletB: j['malletB'] as int?,
  );

  final HokejConfig base;
  final int speedA, speedB;

  /// Mallet radius of each seat: `malletR` unless the config shrinks one (fair play, spec "Config").
  final int malletA, malletB;

  int speedOf(Seat s) => s == Seat.a ? speedA : speedB;
  int malletOf(Seat s) => s == Seat.a ? malletA : malletB;
}

class HokejV2State {
  const HokejV2State({
    required this.config,
    required this.tick,
    required this.puck,
    required this.a,
    required this.b,
    required this.goalsA,
    required this.goalsB,
    required this.pause,
    required this.over,
  });

  final HokejV2Config config;
  final int tick;
  final Puck puck;
  final Mallet a, b;
  final int goalsA, goalsB, pause;
  final bool over;

  Mallet mallet(Seat s) => s == Seat.a ? a : b;
  int goalsOf(Seat s) => s == Seat.a ? goalsA : goalsB;

  HokejV2State copyWith({Mallet? a, Mallet? b, bool? over}) => HokejV2State(
    config: config,
    tick: tick,
    puck: puck,
    a: a ?? this.a,
    b: b ?? this.b,
    goalsA: goalsA,
    goalsB: goalsB,
    pause: pause,
    over: over ?? this.over,
  );

  Map<String, Object?> toJson() => {
    'tick': tick,
    'puck': {'x': puck.x, 'y': puck.y, 'vx': puck.vx, 'vy': puck.vy},
    'a': {'x': a.x, 'y': a.y, 'tx': a.tx, 'ty': a.ty},
    'b': {'x': b.x, 'y': b.y, 'tx': b.tx, 'ty': b.ty},
    'goals': {'a': goalsA, 'b': goalsB},
    'pause': pause,
    'over': over,
  };
}

enum HokejOp { move, tick, timeout }

/// `{by: a|b, op: move, x, y}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class HokejV2Action {
  const HokejV2Action.move(Seat this.by, this.x, this.y) : op = HokejOp.move, n = 0;
  const HokejV2Action.tick(this.n) : by = null, op = HokejOp.tick, x = 0, y = 0;
  const HokejV2Action.timeout() : by = null, op = HokejOp.timeout, x = 0, y = 0, n = 0;

  final Seat? by;
  final HokejOp op;
  final int x, y, n;

  Map<String, Object?> toJson() => switch (op) {
    HokejOp.move => {'by': by!.id, 'op': 'move', 'x': x, 'y': y},
    HokejOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    HokejOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is HokejV2Action && other.by == by && other.op == op && other.x == x && other.y == y && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, x, y, n);
}

class HokejV2Result extends TableResult {
  HokejV2Result(this.scoreA, this.scoreB, this.margins);

  @override
  final int scoreA, scoreB;
  final List<int> margins;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars {
    final d = scoreA - scoreB;
    if (d <= 0) return 0;
    return d >= margins[0] ? 3 : (d >= margins[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => baseJson();
}

/// Mutable mallet of one tick run.
class _M {
  _M(Mallet m) : x = m.x, y = m.y, tx = m.tx, ty = m.ty;

  int x, y, tx, ty;

  Mallet freeze() => Mallet(x, y, tx, ty);

  ({int dx, int dy}) drive(int speed) {
    final dx = tx - x, dy = ty - y;
    final l = isqrt(dx * dx + dy * dy);
    final ox = x, oy = y;
    if (l <= speed) {
      x = tx;
      y = ty;
    } else {
      x += trunc(dx * speed, l);
      y += trunc(dy * speed, l);
    }
    return (dx: x - ox, dy: y - oy);
  }
}

class HokejTable extends TableRules<HokejV2State, HokejV2Action, HokejV2Result> {
  @override
  String get id => 'hokej';
  @override
  int get specVersion => 4;
  @override
  TurnModel get turnModel => TurnModel.realtime;

  @override
  HokejV2State init(Map<String, Object?> config, int seed) => start(HokejV2Config.fromJson(config));

  HokejV2State start(HokejV2Config c) {
    final f = _faceoff(c.base, -1);
    return HokejV2State(config: c, tick: 0, puck: f.puck, a: f.a, b: f.b, goalsA: 0, goalsB: 0, pause: 0, over: false);
  }

  ({Puck puck, Mallet a, Mallet b}) _faceoff(HokejConfig c, int side) {
    final x = c.w ~/ 2;
    return (
      puck: Puck(x, c.h ~/ 2 + side * c.serveY, 0, 0),
      a: Mallet(x, c.homeY, x, c.homeY),
      b: Mallet(x, c.h - c.homeY, x, c.h - c.homeY),
    );
  }

  @override
  Seat? toMove(HokejV2State s) => null;

  @override
  List<HokejV2Action> legalActions(HokejV2State s, Seat seat) => const [];

  @override
  HokejV2State apply(HokejV2State s, HokejV2Action a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case HokejOp.timeout:
        return s.copyWith(over: true);
      case HokejOp.move:
        final t = s.config.base.clipHalf(a.x, a.y, top: a.by == Seat.b);
        final m = s.mallet(a.by!);
        final moved = Mallet(m.x, m.y, t.x, t.y);
        return a.by == Seat.a ? s.copyWith(a: moved) : s.copyWith(b: moved);
      case HokejOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        return _ticks(s, a.n);
    }
  }

  HokejV2State _ticks(HokejV2State s0, int n) {
    final c = s0.config.base;
    var tick = s0.tick, pause = s0.pause, goalsA = s0.goalsA, goalsB = s0.goalsB, over = false;
    var p = Body(x: s0.puck.x, y: s0.puck.y, vx: s0.puck.vx, vy: s0.puck.vy, r: 0);
    var ma = _M(s0.a), mb = _M(s0.b);
    for (var k = 0; k < n && !over; k++) {
      tick += 1;
      if (pause > 0) {
        pause -= 1;
        continue;
      }
      final va = ma.drive(s0.config.speedA);
      final vb = mb.drive(s0.config.speedB);
      final x0 = p.x, y0 = p.y;
      p.x += p.vx;
      p.y += p.vy;
      final r = c.puckR, e = c.eWall, mid = c.w ~/ 2;
      if (p.y < 0 || p.y > c.h) {
        final top = p.y > c.h;
        var xc = x0;
        if (!top && y0 > 0) xc = x0 + trunc(p.vx * y0, y0 - p.y);
        if (top && y0 < c.h) xc = x0 + trunc(p.vx * (c.h - y0), p.y - y0);
        if ((xc - mid).abs() <= c.goalHalf) {
          if (top) {
            goalsA += 1;
          } else {
            goalsB += 1;
          }
          final f = _faceoff(c, top ? 1 : -1);
          p = Body(x: f.puck.x, y: f.puck.y, r: 0);
          ma = _M(f.a);
          mb = _M(f.b);
          pause = c.goalPause;
          over = goalsA >= c.goals || goalsB >= c.goals;
          continue;
        }
        p.y = top ? 2 * c.h - p.y : 0 - p.y;
        p.vy = 0 - trunc(p.vy * e, 1000);
      }
      if ((p.x - r < 0 && p.vx < 0) || (p.x + r > c.w && p.vx > 0)) p.vx = 0 - trunc(p.vx * e, 1000);
      if (((p.y - r < 0 && p.vy < 0) || (p.y + r > c.h && p.vy > 0)) && (p.x - mid).abs() > c.goalHalf) {
        p.vy = 0 - trunc(p.vy * e, 1000);
      }
      _mallet(c, p, ma, va, s0.config.malletA);
      _mallet(c, p, mb, vb, s0.config.malletB);
      final sp = isqrt(p.vx * p.vx + p.vy * p.vy);
      if (sp > c.maxPuck) {
        p.vx = trunc(p.vx * c.maxPuck, sp);
        p.vy = trunc(p.vy * c.maxPuck, sp);
      }
      friction(p, c.dec);
    }
    return HokejV2State(
      config: s0.config,
      tick: tick,
      puck: Puck(p.x, p.y, p.vx, p.vy),
      a: ma.freeze(),
      b: mb.freeze(),
      goalsA: goalsA,
      goalsB: goalsB,
      pause: pause,
      over: over,
    );
  }

  /// GTT v2 step 7 for one mallet of radius [malletR]: bounce off it (relative velocity), then push the puck out
  /// to touching.
  void _mallet(HokejConfig c, Body p, _M m, ({int dx, int dy}) mv, int malletR) {
    final rr = c.puckR + malletR;
    final dx = p.x - m.x, dy = p.y - m.y;
    final d2 = dx * dx + dy * dy;
    if (d2 <= 0 || d2 >= rr * rr) return;
    final vn = (p.vx - mv.dx) * dx + (p.vy - mv.dy) * dy;
    if (vn < 0) {
      final k = trunc(vn * (1000 + c.eMallet) * 1000, d2);
      p.vx -= trunc(k * dx, 1000000);
      p.vy -= trunc(k * dy, 1000000);
    }
    final l = isqrt(d2);
    final r = c.puckR;
    p.x = clampInt(m.x + trunc(dx * rr, l), r, c.w - r);
    p.y = m.y + trunc(dy * rr, l);
    if ((p.x - c.w ~/ 2).abs() > c.goalHalf) p.y = clampInt(p.y, r, c.h - r);
  }

  @override
  HokejV2Action aiAction(HokejV2State s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final c = s.config.base;
    if (seat == Seat.b) {
      final t = hokejAiTarget(c, (x: s.puck.x, y: s.puck.y), (x: s.b.x, y: s.b.y));
      return HokejV2Action.move(Seat.b, t.x, t.y);
    }
    // Mirror the table so seat A looks like GTT's automaton at the top, then mirror the target back.
    final t = hokejAiTarget(c, (x: s.puck.x, y: c.h - s.puck.y), (x: s.a.x, y: c.h - s.a.y));
    return HokejV2Action.move(Seat.a, t.x, c.h - t.y);
  }

  @override
  HokejV2Result? result(HokejV2State s) => s.over ? HokejV2Result(s.goalsA, s.goalsB, s.config.base.starMargins) : null;

  @override
  List<GameEvent> events(HokejV2State prev, HokejV2Action a, HokejV2State next) {
    final out = <GameEvent>[];
    final goals = next.config.base.goals;
    for (final seat in Seat.values) {
      if (next.goalsOf(seat) > prev.goalsOf(seat)) {
        out.add(GameEvent(GameEventType.scored, seat: seat, detail: '${next.goalsOf(seat)}'));
        if (!next.over && next.goalsOf(seat) == goals - 1) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  @override
  Map<String, Object?> view(HokejV2State s, Seat? seat) => s.toJson();

  @override
  HokejV2Action actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const HokejV2Action.timeout(),
    'clock' => HokejV2Action.tick(json['n'] as int),
    final by => HokejV2Action.move(Seat.fromId(by as String), json['x'] as int, json['y'] as int),
  };

  @override
  Map<String, Object?> actionToJson(HokejV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(HokejV2State s) => s.toJson();
}
