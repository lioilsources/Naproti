import 'package:table_api/table_api.dart';

import 'model.dart';

/// Pinkání, specs/games/pinkani.md version 2: a paddle at each edge, the ball speeds up with every hit, first to
/// `points`. Realtime in ticks; both paddles follow seat actions, the guide is `aiAction`. Pure Dart: no Flutter.
class PinkaniRules extends TableRules<PinkaniState, PinkaniAction, PinkaniResult> {
  @override
  String get id => 'pinkani';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.realtime;

  @override
  PinkaniState init(Map<String, Object?> config, int seed) => start(PinkaniConfig.fromJson(config), seed);

  PinkaniState start(PinkaniConfig c, int seed) {
    final mid = c.w ~/ 2;
    return PinkaniState(
      config: c,
      tick: 0,
      ball: PinkaniBall(mid, c.h ~/ 2, 0, 0),
      a: PinkaniPaddle(mid, mid),
      b: PinkaniPaddle(mid, mid),
      scoreA: 0,
      scoreB: 0,
      speed: c.speedStart,
      hits: 0,
      serves: 0,
      pause: c.pointPause,
      over: false,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(PinkaniState s) => null;

  /// Continuous input: no sample of moves (spec "Akce"); legality is [isLegal].
  @override
  List<PinkaniAction> legalActions(PinkaniState s, Seat seat) => const [];

  @override
  bool isLegal(PinkaniState s, Seat seat, PinkaniAction action) =>
      !s.over &&
      switch (action.op) {
        PinkaniOp.move => action.by == seat,
        PinkaniOp.tick => action.n >= 1,
        PinkaniOp.timeout => true,
      };

  @override
  PinkaniState apply(PinkaniState s, PinkaniAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case PinkaniOp.timeout:
        return s.copyWith(over: true);
      case PinkaniOp.move:
        final p = PinkaniPaddle(s.paddle(a.by!).x, s.config.clipPaddle(a.x, a.by!));
        return a.by == Seat.a ? s.copyWith(a: p) : s.copyWith(b: p);
      case PinkaniOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        return _ticks(s, a.n);
    }
  }

  static int _drive(PinkaniPaddle p, int speed) {
    final d = p.tx - p.x;
    if (d.abs() <= speed) return p.tx;
    return p.x + (d > 0 ? speed : -speed);
  }

  PinkaniState _ticks(PinkaniState s0, int n) {
    final c = s0.config;
    final r = c.ballR, mid = c.w ~/ 2;
    final rng = Prng(s0.rng);
    var tick = s0.tick, pause = s0.pause, speed = s0.speed, hits = s0.hits, serves = s0.serves;
    var scoreA = s0.scoreA, scoreB = s0.scoreB, over = false;
    var ax = s0.a.x, bx = s0.b.x;
    var x = s0.ball.x, y = s0.ball.y, vx = s0.ball.vx, vy = s0.ball.vy;
    for (var k = 0; k < n && !over; k++) {
      tick += 1;
      // 1. Paddles drive towards their targets, also during a pause.
      ax = _drive(PinkaniPaddle(ax, s0.a.tx), c.speedA);
      bx = _drive(PinkaniPaddle(bx, s0.b.tx), c.speedB);
      // 2. Pause: the ball rests in the middle; when it ends, the serve flies to the receiver.
      if (pause > 0) {
        pause -= 1;
        if (pause == 0) {
          final side = rng.nextInt(2 * c.serveBend + 1) - c.serveBend;
          vx = speed * side ~/ 1000;
          vy = _forward(speed, vx);
          if (serves.isEven) vy = -vy;
        }
        continue;
      }
      // 3. Move, 4. side walls.
      final x0 = x, y0 = y, vx0 = vx;
      x += vx;
      y += vy;
      if (x < r) {
        x = 2 * r - x;
        vx = -vx;
      } else if (x > c.w - r) {
        x = 2 * (c.w - r) - x;
        vx = -vx;
      }
      // 5. Paddle of the seat the ball flies to: crossing its line within reach is a hit.
      final toA = vy < 0;
      final line = c.lineOf(toA ? Seat.a : Seat.b);
      final px = toA ? ax : bx;
      final reach = c.halfOf(toA ? Seat.a : Seat.b) + r;
      if (toA ? (y0 >= line && y < line) : (y0 <= line && y > line)) {
        final xc = _clamp(x0 + vx0 * (line - y0) ~/ (y - y0), r, c.w - r);
        final off = xc - px;
        if (off.abs() <= reach) {
          hits += 1;
          speed = speed + c.speedStep > c.speedMax ? c.speedMax : speed + c.speedStep;
          vx = speed * c.bend * off ~/ (1000 * reach);
          vy = _forward(speed, vx);
          if (!toA) vy = -vy;
          x = xc;
          y = line;
        }
      }
      // 6. Out past an edge: a point for the other seat, then the next serve.
      if (y < 0 || y > c.h) {
        if (y < 0) {
          scoreB += 1;
        } else {
          scoreA += 1;
        }
        over = scoreA >= c.points || scoreB >= c.points;
        x = mid;
        y = c.h ~/ 2;
        vx = 0;
        vy = 0;
        speed = c.speedStart;
        hits = 0;
        serves += 1;
        pause = c.pointPause;
      }
    }
    return PinkaniState(
      config: c,
      tick: tick,
      ball: PinkaniBall(x, y, vx, vy),
      a: PinkaniPaddle(ax, s0.a.tx),
      b: PinkaniPaddle(bx, s0.b.tx),
      scoreA: scoreA,
      scoreB: scoreB,
      speed: speed,
      hits: hits,
      serves: serves,
      pause: pause,
      over: over,
      rng: rng.state,
    );
  }

  /// Speed along the field for a total [speed] and sideways [vx]; at least 1.
  static int _forward(int speed, int vx) {
    final f = isqrtInt(speed * speed - vx * vx);
    return f < 1 ? 1 : f;
  }

  static int _clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  /// Where the ball's centre will cross [seat]'s paddle line, walls folded in; null when it does not fly there.
  int? landing(PinkaniState s, Seat seat) {
    final c = s.config, b = s.ball;
    if (s.pause > 0 || (seat == Seat.a ? b.vy >= 0 : b.vy <= 0)) return null;
    final t = (c.lineOf(seat) - b.y) ~/ b.vy;
    final raw = b.x + b.vx * (t < 0 ? 0 : t);
    final span = c.w - 2 * c.ballR;
    var m = (raw - c.ballR) % (2 * span);
    if (m > span) m = 2 * span - m;
    return c.ballR + m;
  }

  /// The guide's target: the predicted landing, shifted by the level's attack (angle away from the other paddle) and
  /// an aim error from its own stream; the middle while the ball flies away. Speed and reaction delay are the UI's
  /// (config `speedA|B`, `aiReact`).
  @override
  PinkaniAction aiAction(PinkaniState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final c = s.config;
    final land = landing(s, seat);
    if (land == null) return PinkaniAction.move(seat, c.clipPaddle(c.w ~/ 2, seat));
    final l = (level - 1).clamp(0, 4);
    final e = c.aiError[l];
    final err = e > 0 ? ai.nextInt(2 * e + 1) - e : 0;
    // Meet the ball off centre so it bends away from the other paddle: right of the ball sends it left.
    final away = s.paddle(seat.other).x >= c.w ~/ 2 ? c.aiAttack[l] : -c.aiAttack[l];
    return PinkaniAction.move(seat, c.clipPaddle(land + away + err, seat));
  }

  @override
  PinkaniResult? result(PinkaniState s) => s.over ? PinkaniResult(s.scoreA, s.scoreB, s.config.starMargins) : null;

  @override
  List<GameEvent> events(PinkaniState prev, PinkaniAction a, PinkaniState next) {
    final out = <GameEvent>[];
    final c = next.config;
    if (prev.hits < c.rallyStreak && next.hits >= c.rallyStreak) {
      out.add(GameEvent(GameEventType.streak, detail: '${next.hits}'));
    }
    for (final seat in Seat.values) {
      if (next.scoreOf(seat) > prev.scoreOf(seat)) {
        out.add(GameEvent(GameEventType.scored, seat: seat, detail: '${next.scoreOf(seat)}'));
        if (!next.over && next.scoreOf(seat) == c.points - 1) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  @override
  Map<String, Object?> view(PinkaniState s, Seat? seat) => s.toJson()..remove('rng');

  @override
  PinkaniAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const PinkaniAction.timeout(),
    'clock' => PinkaniAction.tick(json['n'] as int),
    final by => PinkaniAction.move(Seat.fromId(by as String), json['x'] as int),
  };

  @override
  Map<String, Object?> actionToJson(PinkaniAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PinkaniState s) => s.toJson();
}
