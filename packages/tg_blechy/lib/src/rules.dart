import 'package:table_api/table_api.dart';

import 'model.dart';

/// Blechy, specs/games/blechy.md version 1. Pure Dart: no Flutter here (a test checks it).
/// A flick is a hop: the rules resolve the landing point from the aim and the seat's scatter, no physics.
class BlechyRules extends TableRules<BlechyState, BlechyAction, BlechyResult> {
  @override
  String get id => 'blechy';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  BlechyState init(Map<String, Object?> config, int seed) => start(BlechyConfig.fromJson(config), seed);

  BlechyState start(BlechyConfig c, int seed) {
    List<BlechyCounter> hand(Seat s) {
      final p = c.start(s);
      return List.unmodifiable([for (var i = 0; i < c.counters; i++) BlechyCounter(CounterAt.hand, p.x, p.y)]);
    }

    return BlechyState(
      config: c,
      a: hand(Seat.a),
      b: hand(Seat.b),
      turn: Seat.a,
      usedA: 0,
      usedB: 0,
      over: false,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(BlechyState s) => s.over ? null : s.turn;

  /// A sample: for each flickable counter the bowl's middle and points `approachMm` from it towards the seat's
  /// own edge, to the left and to the right. Any aim on the field is legal ([isLegal]).
  @override
  List<BlechyAction> legalActions(BlechyState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config;
    final toward = seat == Seat.a ? -c.approachMm : c.approachMm;
    final aims = [
      (c.midX, c.midY),
      (c.midX, c.midY + toward),
      (c.midX - c.approachMm, c.midY),
      (c.midX + c.approachMm, c.midY),
    ];
    return [
      for (final p in s.flickable(seat))
        for (final (x, y) in aims)
          if (c.onField(x, y)) BlechyAction(seat, p, x, y),
    ];
  }

  @override
  bool isLegal(BlechyState s, Seat seat, BlechyAction action) =>
      !s.over &&
      action.by == seat &&
      seat == s.turn &&
      s.flickable(seat).contains(action.piece) &&
      s.config.onField(action.x, action.y);

  @override
  BlechyState apply(BlechyState s, BlechyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    final by = a.by;
    if (by == null) return _with(s, over: true);
    if (!isLegal(s, by, a)) throw IllegalAction(id, a.toJson());
    final c = s.config;
    final from = s.of(by)[a.piece];
    final d = isqrt((a.x - from.x) * (a.x - from.x) + (a.y - from.y) * (a.y - from.y));
    final sc = c.scatterFor(by, d);
    final r = Prng(s.rng);
    final lx = c.clampX(a.x + r.nextInt(2 * sc + 1) - sc);
    final ly = c.clampY(a.y + r.nextInt(2 * sc + 1) - sc);
    final landed = settle(c, lx, ly);
    final counters = {
      Seat.a: [...s.a],
      Seat.b: [...s.b],
    };
    counters[by]![a.piece] = landed;
    if (landed.at == CounterAt.field) {
      final reach = 2 * c.counterR;
      for (final seat in Seat.values) {
        final cs = seat == Seat.a ? s.a : s.b;
        for (var i = 0; i < cs.length; i++) {
          final o = cs[i];
          if (o.at != CounterAt.field || (seat == by && i == a.piece)) continue;
          var dx = o.x - lx, dy = o.y - ly;
          if (dx * dx + dy * dy >= reach * reach) continue;
          if (dx == 0 && dy == 0) dy = by == Seat.a ? 1 : -1;
          final dd = isqrt(dx * dx + dy * dy);
          counters[seat]![i] = settle(c, c.clampX(lx + dx * reach ~/ dd), c.clampY(ly + dy * reach ~/ dd));
        }
      }
    }
    final next = BlechyState(
      config: c,
      a: List.unmodifiable(counters[Seat.a]!),
      b: List.unmodifiable(counters[Seat.b]!),
      turn: by.other,
      usedA: s.usedA + (by == Seat.a ? 1 : 0),
      usedB: s.usedB + (by == Seat.b ? 1 : 0),
      over: false,
      rng: r.state,
    );
    // A round ends after B: then the game ends when someone has every counter in the bowl or the flicks are
    // used up. It also ends at once when the seat to move has nothing left to flick.
    final roundDone = next.usedA == next.usedB;
    final done =
        next.flickable(next.turn).isEmpty ||
        (roundDone &&
            (next.potted(Seat.a) == c.counters || next.potted(Seat.b) == c.counters || next.usedB >= c.flicks));
    return done ? _with(next, over: true) : next;
  }

  /// Where a counter coming down at (x, y) rests: in the bowl, slid off its rim, or right there (spec step 3).
  static BlechyCounter settle(BlechyConfig c, int x, int y) {
    final d2 = c.bowlD2(x, y);
    if (d2 <= c.bowlR * c.bowlR) return BlechyCounter(CounterAt.bowl, x, y);
    final rim = c.bowlR + c.counterR;
    if (d2 >= rim * rim) return BlechyCounter(CounterAt.field, x, y);
    final d = isqrt(d2);
    return BlechyCounter(
      CounterAt.field,
      c.clampX(c.midX + (x - c.midX) * rim ~/ d),
      c.clampY(c.midY + (y - c.midY) * rim ~/ d),
    );
  }

  BlechyState _with(BlechyState s, {required bool over}) => BlechyState(
    config: s.config,
    a: s.a,
    b: s.b,
    turn: s.turn,
    usedA: s.usedA,
    usedB: s.usedB,
    over: over,
    rng: s.rng,
  );

  @override
  BlechyResult? result(BlechyState s) =>
      s.over ? BlechyResult(s.potted(Seat.a), s.potted(Seat.b), s.config.starMargins) : null;

  /// The flickable counter closest to the bowl (spec "AI").
  static int nearest(BlechyState s, Seat seat) {
    final c = s.config;
    var best = -1, bestD2 = 0;
    for (final p in s.flickable(seat)) {
      final o = s.of(seat)[p];
      final d2 = c.bowlD2(o.x, o.y);
      if (best < 0 || d2 < bestD2) {
        best = p;
        bestD2 = d2;
      }
    }
    return best;
  }

  @override
  BlechyAction aiAction(BlechyState s, Seat seat, int level, Prng ai) {
    final c = s.config;
    if (s.over || seat != s.turn || level < 1 || level > c.aiAimErr.length) {
      throw IllegalAction(id, {'by': seat.id, 'level': level});
    }
    final p = nearest(s, seat);
    var x = c.midX, y = c.midY;
    final e = c.aiAimErr[level - 1];
    if (e > 0) {
      x += ai.nextInt(2 * e + 1) - e;
      y += ai.nextInt(2 * e + 1) - e;
    }
    return BlechyAction(seat, p, c.clampX(x), c.clampY(y));
  }

  /// Order: `moved`, `moved` (nudge), `scored`, `scored` (nudge), `missed`, `nearWin`, then `won`/`draw` or
  /// `turnPassed` (spec "Události").
  @override
  List<GameEvent> events(BlechyState prev, BlechyAction a, BlechyState next) {
    final by = a.by;
    if (by == null) return [_end(next)];
    final out = [
      GameEvent(GameEventType.moved, seat: by, pieces: [prev.idOf(by, a.piece)]),
    ];
    final nudged = <int>[], fell = <(Seat, int)>[];
    for (final seat in Seat.values) {
      for (var i = 0; i < prev.of(seat).length; i++) {
        if (seat == by && i == a.piece) continue;
        final was = prev.of(seat)[i], now = next.of(seat)[i];
        if (was == now) continue;
        nudged.add(prev.idOf(seat, i));
        if (now.at == CounterAt.bowl) fell.add((seat, i));
      }
    }
    if (nudged.isNotEmpty) out.add(GameEvent(GameEventType.moved, seat: by, pieces: nudged, detail: 'nudge'));
    final mine = next.of(by)[a.piece].at == CounterAt.bowl;
    if (mine) out.add(GameEvent(GameEventType.scored, seat: by, pieces: [prev.idOf(by, a.piece)]));
    for (final (seat, i) in fell) {
      out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [prev.idOf(seat, i)], detail: 'nudge'));
    }
    if (!mine) out.add(GameEvent(GameEventType.missed, seat: by, pieces: [prev.idOf(by, a.piece)]));
    final last = prev.config.counters - 1;
    for (final seat in Seat.values) {
      if (next.potted(seat) == last && prev.potted(seat) < last) {
        out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
    }
    out.add(next.over ? _end(next) : GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _end(BlechyState s) {
    final w = result(s)!.winner;
    return w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w);
  }

  /// `score` when the aim is in the bowl and the scatter fits it, `risk` when it does not, else `develop`.
  @override
  HintReason explain(BlechyState s, BlechyAction a) {
    final by = a.by;
    if (by == null || !s.flickable(by).contains(a.piece)) return HintReason.generic;
    final c = s.config;
    if (c.bowlD2(a.x, a.y) > c.bowlR * c.bowlR) return HintReason.develop;
    final from = s.of(by)[a.piece];
    final d = isqrt((a.x - from.x) * (a.x - from.x) + (a.y - from.y) * (a.y - from.y));
    return c.scatterFor(by, d) <= c.bowlR ? HintReason.score : HintReason.risk;
  }

  @override
  Map<String, Object?> view(BlechyState s, Seat? seat) => s.toJson()..remove('rng');

  @override
  BlechyAction actionFromJson(Map<String, Object?> json) => json['by'] == 'timeout'
      ? const BlechyAction.timeout()
      : BlechyAction(Seat.fromId(json['by'] as String), json['piece'] as int, json['x'] as int, json['y'] as int);

  @override
  Map<String, Object?> actionToJson(BlechyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(BlechyState s) => s.toJson();
}
