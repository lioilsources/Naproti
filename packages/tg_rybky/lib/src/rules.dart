import 'package:table_api/table_api.dart';

import 'pond.dart';

export 'pond.dart';

/// Rybičky, specs/games/rybky.md version 2. Pure Dart: no Flutter here (a test checks it).
class RybkyRules extends TableRules<RybkyState, RybkyAction, RybkyResult> {
  @override
  String get id => 'rybky';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  RybkyState init(Map<String, Object?> config, int seed) {
    final c = RybkyConfig.fromJson(config);
    final r = Prng(seed);
    final fish = <Fish>[];
    for (var i = 0; i < c.startPairs; i++) {
      fish.addAll(_pair(c, r, fish.length, inside: true));
    }
    return RybkyState(
      config: c,
      tick: 0,
      fish: List.unmodifiable(fish),
      nextId: fish.length,
      nextSpawn: c.spawnEvery,
      scoreA: 0,
      scoreB: 0,
      caughtA: 0,
      caughtB: 0,
      readyA: c.delayOf(Seat.a),
      readyB: c.delayOf(Seat.b),
      over: false,
      rng: r.state,
    );
  }

  /// A new fish and its twin turned about the pond centre (spec "Průběh", rng order: size, y, side, vy, [x]).
  static List<Fish> _pair(RybkyConfig c, Prng r, int id, {required bool inside}) {
    final roll = r.nextInt(100);
    final size = roll < c.sizePct[0] ? 0 : (roll < c.sizePct[0] + c.sizePct[1] ? 1 : 2);
    final y = c.bank + r.nextInt(c.height - 2 * c.bank + 1);
    final side = r.nextInt(2);
    final vy = r.nextInt(2 * c.maxVy + 1) - c.maxVy;
    final x = inside ? r.nextInt(c.width + 1) : (side == 0 ? -c.out : c.width + c.out);
    final vx = side == 0 ? c.speed[size] : -c.speed[size];
    final f = Fish(id: id, size: size, x: x, y: y, vx: vx, vy: vy);
    return [f, Fish(id: id + 1, size: size, x: c.width - x, y: c.height - y, vx: -vx, vy: -vy)];
  }

  @override
  Seat? toMove(RybkyState s) => null;

  /// True when [seat] may cast now (not over, its line is back).
  bool canCast(RybkyState s, Seat seat) => !s.over && s.tick >= s.readyOf(seat);

  /// True when ([x], [y]) is in the half of [seat]: A from the middle line down to its bank, B above it.
  static bool inHalf(RybkyConfig c, Seat seat, int x, int y) =>
      x >= 0 && x <= c.width && (seat == Seat.a ? y >= c.half && y <= c.height : y >= 0 && y < c.half);

  /// Fish [seat] may catch now: in the pond and in its half, in list order.
  List<Fish> targets(RybkyState s, Seat seat) => [
    for (final f in s.fish)
      if (inHalf(s.config, seat, f.x, f.y)) f,
  ];

  /// The fish a cast at ([x], [y]) catches: the nearest target within its radius plus `reach`, lower id on a tie.
  Fish? hooked(RybkyState s, Seat seat, int x, int y) {
    Fish? best;
    var bestD = 0;
    for (final f in targets(s, seat)) {
      final dx = f.x - x, dy = f.y - y, r = s.config.fishR[f.size] + s.config.reach;
      final d = dx * dx + dy * dy;
      if (d <= r * r && (best == null || d < bestD)) {
        best = f;
        bestD = d;
      }
    }
    return best;
  }

  /// A sample for soak and random play: a cast at the centre of every target. Any point of the own half is legal.
  @override
  List<RybkyAction> legalActions(RybkyState s, Seat seat) =>
      canCast(s, seat) ? [for (final f in targets(s, seat)) RybkyAction.cast(seat, f.x, f.y)] : const [];

  @override
  bool isLegal(RybkyState s, Seat seat, RybkyAction action) =>
      action.op == RybkyOp.cast && action.by == seat && canCast(s, seat) && inHalf(s.config, seat, action.x, action.y);

  @override
  RybkyState apply(RybkyState s, RybkyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case RybkyOp.timeout:
        return s.copy(over: true);
      case RybkyOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        var t = s;
        for (var k = 0; k < a.n && !t.over; k++) {
          t = _tick(t);
        }
        return t;
      case RybkyOp.cast:
        final seat = a.by!;
        if (!isLegal(s, seat, a)) throw IllegalAction(id, a.toJson());
        final f = hooked(s, seat, a.x, a.y);
        final c = s.config;
        final hold = c.delayOf(seat);
        if (f == null) return s.copyReady(seat, s.tick + c.missTicks + hold);
        final pts = c.points[f.size];
        return s
            .copyReady(seat, s.tick + c.reelTicks + hold)
            .copy(
              fish: List.unmodifiable(s.fish.where((x) => x.id != f.id)),
              scoreA: seat == Seat.a ? s.scoreA + pts : null,
              scoreB: seat == Seat.b ? s.scoreB + pts : null,
              caughtA: seat == Seat.a ? s.caughtA + 1 : null,
              caughtB: seat == Seat.b ? s.caughtB + 1 : null,
            );
    }
  }

  /// One tick (spec "Průběh"): fish swim and bounce, escaped fish leave, a pair may come, the clock may end it.
  RybkyState _tick(RybkyState s) {
    final c = s.config;
    final tick = s.tick + 1;
    final fish = <Fish>[];
    for (final f in s.fish) {
      final m = f.moved(c);
      if (m.x >= -c.out && m.x <= c.width + c.out) fish.add(m);
    }
    var nextSpawn = s.nextSpawn - 1, nextId = s.nextId, rng = s.rng;
    if (nextSpawn <= 0) {
      nextSpawn = c.spawnEvery;
      if (fish.length + 2 <= c.maxFish) {
        final r = Prng(rng);
        fish.addAll(_pair(c, r, nextId, inside: false));
        nextId += 2;
        rng = r.state;
      }
    }
    return s.copy(
      tick: tick,
      fish: List.unmodifiable(fish),
      nextId: nextId,
      nextSpawn: nextSpawn,
      rng: rng,
      over: tick >= c.gameTicks,
    );
  }

  @override
  RybkyAction aiAction(RybkyState s, Seat seat, int level, Prng ai) {
    final t = targets(s, seat);
    if (!canCast(s, seat) || t.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final c = s.config;
    if (ai.nextInt(100) < c.aiMissPct[level - 1]) {
      final x = ai.nextInt(c.width + 1);
      final y = seat == Seat.a ? c.half + ai.nextInt(c.height - c.half + 1) : ai.nextInt(c.half);
      return RybkyAction.cast(seat, x, y);
    }
    Fish pick;
    if (ai.nextInt(100) < c.aiBigPct[level - 1]) {
      pick = t.first;
      for (final f in t) {
        if (f.size > pick.size) pick = f;
      }
    } else {
      pick = t[ai.nextInt(t.length)];
    }
    return RybkyAction.cast(seat, pick.x, pick.y);
  }

  @override
  RybkyResult? result(RybkyState s) =>
      s.over ? RybkyResult(s.scoreA, s.scoreB, s.caughtA, s.caughtB, s.config.starLead) : null;

  @override
  List<GameEvent> events(RybkyState prev, RybkyAction a, RybkyState next) {
    final out = <GameEvent>[];
    if (a.op == RybkyOp.cast) {
      final seat = a.by!;
      final left = {for (final f in next.fish) f.id};
      final caught = prev.fish.where((f) => !left.contains(f.id)).toList();
      if (caught.isEmpty) {
        out.add(GameEvent(GameEventType.missed, seat: seat));
      } else {
        final f = caught.single;
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [f.id], detail: sizeNames[f.size]));
        final other = seat.other;
        if (prev.scoreOf(seat) < prev.scoreOf(other) && next.scoreOf(seat) > next.scoreOf(other)) {
          out.add(GameEvent(GameEventType.comeback, seat: seat));
        }
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  /// Nothing is hidden from a seat; only the rng (the fish still to come) stays out.
  @override
  Map<String, Object?> view(RybkyState s, Seat? seat) => s.toJson()..remove('rng');

  @override
  HintReason explain(RybkyState s, RybkyAction action) =>
      action.op == RybkyOp.cast && hooked(s, action.by!, action.x, action.y) != null
      ? HintReason.score
      : HintReason.generic;

  @override
  RybkyAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const RybkyAction.timeout(),
    'clock' => RybkyAction.tick(json['n'] as int),
    final by => RybkyAction.cast(Seat.fromId(by as String), json['x'] as int, json['y'] as int),
  };

  @override
  Map<String, Object?> actionToJson(RybkyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(RybkyState s) => s.toJson();
}
