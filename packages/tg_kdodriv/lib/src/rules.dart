import 'dart:math' as math;

import 'package:table_api/table_api.dart';

import 'state.dart';

export 'state.dart';

/// Kdo dřív, specs/games/kdodriv.md version 2. Pure Dart: no Flutter here (a test checks it).
class KdodrivRules extends TableRules<KdodrivState, KdodrivAction, KdodrivResult> {
  @override
  String get id => 'kdodriv';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  KdodrivState init(Map<String, Object?> config, int seed) => _deal(
    KdodrivConfig.fromJson(config),
    Prng(seed),
    round: 1,
    extra: 0,
    scoreA: 0,
    scoreB: 0,
    tick: 0,
    last: (null, -1, 'none'),
  );

  /// Deals a round (spec "Průběh", rng order: kind, wait, the challenge, look).
  KdodrivState _deal(
    KdodrivConfig c,
    Prng r, {
    required int round,
    required int extra,
    required int scoreA,
    required int scoreB,
    required int tick,
    required (Seat?, int, String) last,
  }) {
    final kind = c.kinds[r.nextInt(c.kinds.length)];
    final wait = c.waitMin + r.nextInt(c.waitMax - c.waitMin + 1);
    var grid = const <int>[], options = const <int>[];
    var target = -1, count = -1;
    if (kind == 1) {
      target = r.nextInt(c.animals);
      final spot = r.nextInt(c.cells);
      grid = List.unmodifiable([
        for (var i = 0; i < c.cells; i++)
          if (i == spot) target else _other(r.nextInt(c.animals - 1), target),
      ]);
    } else if (kind == 2) {
      count = c.countMin + r.nextInt(c.countMax - c.countMin + 1);
      final lo = math.max(1, count - r.nextInt(c.choices));
      options = List.unmodifiable([for (var i = 0; i < c.choices; i++) lo + i]);
    }
    final look = r.nextU32();
    return KdodrivState(
      config: c,
      round: round,
      extra: extra,
      kind: kind,
      phase: 0,
      left: wait,
      grid: grid,
      target: target,
      count: count,
      options: options,
      look: look,
      scoreA: scoreA,
      scoreB: scoreB,
      lastSeat: last.$1,
      lastPick: last.$2,
      outcome: last.$3,
      tick: tick,
      over: false,
      rng: r.state,
    );
  }

  static int _other(int v, int target) => v >= target ? v + 1 : v;

  @override
  Seat? toMove(KdodrivState s) => null;

  /// True when [seat] may tap now (also too early, in `ready`).
  bool canTap(KdodrivState s, Seat seat) => !s.over && !s.done;

  @override
  List<KdodrivAction> legalActions(KdodrivState s, Seat seat) =>
      canTap(s, seat) ? [for (var p = 0; p < s.picks; p++) KdodrivAction.tap(seat, p)] : const [];

  @override
  KdodrivState apply(KdodrivState s, KdodrivAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case KdodrivOp.timeout:
        return s.copy(over: true);
      case KdodrivOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        var t = s;
        for (var k = 0; k < a.n && !t.over; k++) {
          t = _tick(t);
        }
        return t;
      case KdodrivOp.tap:
        final seat = a.by!;
        if (!canTap(s, seat) || a.pick < 0 || a.pick >= s.picks) throw IllegalAction(id, a.toJson());
        // A tap before the challenge shows to the seat is too early (`ready`, or `go` held back by `delay`).
        final outcome = s.waits(seat) ? 'early' : (a.pick == s.answer ? 'win' : 'wrong');
        final gets = outcome == 'win' ? seat : seat.other;
        return s.copy(
          phase: 2,
          left: s.config.showTicks,
          scoreA: gets == Seat.a ? s.scoreA + 1 : null,
          scoreB: gets == Seat.b ? s.scoreB + 1 : null,
          last: (seat, a.pick, outcome),
        );
    }
  }

  KdodrivState _tick(KdodrivState s) {
    final t = s.copy(tick: s.tick + 1, left: s.left - 1);
    if (t.left > 0) return t;
    final c = s.config;
    if (t.ready) return t.copy(phase: 1, left: c.goTicks);
    if (t.go) return t.copy(phase: 2, left: c.showTicks, last: (null, -1, 'none'));
    final tie = t.scoreA == t.scoreB;
    if (t.round >= c.rounds && (!tie || t.extra >= c.extraRounds)) return t.copy(over: true);
    return _deal(
      c,
      Prng(t.rng),
      round: t.round + 1,
      extra: t.round >= c.rounds ? t.extra + 1 : t.extra,
      scoreA: t.scoreA,
      scoreB: t.scoreB,
      tick: t.tick,
      last: (t.lastSeat, t.lastPick, t.outcome),
    );
  }

  @override
  KdodrivAction aiAction(KdodrivState s, Seat seat, int level, Prng ai) {
    if (!canTap(s, seat)) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (s.waits(seat) || s.kind == 0) return KdodrivAction.tap(seat, 0);
    final right = s.answer;
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) {
      final others = [
        for (var p = 0; p < s.picks; p++)
          if (p != right) p,
      ];
      return KdodrivAction.tap(seat, others[ai.nextInt(others.length)]);
    }
    return KdodrivAction.tap(seat, right);
  }

  @override
  KdodrivResult? result(KdodrivState s) =>
      s.over ? KdodrivResult(s.scoreA, s.scoreB, s.round, s.config.starLead) : null;

  @override
  List<GameEvent> events(KdodrivState prev, KdodrivAction a, KdodrivState next) {
    final out = <GameEvent>[];
    if (a.op == KdodrivOp.tap) {
      final seat = a.by!;
      if (next.outcome == 'win') {
        out.add(GameEvent(GameEventType.scored, seat: seat, cells: [a.pick], detail: prev.kindId));
      } else {
        out.add(GameEvent(GameEventType.mismatched, seat: seat, cells: [a.pick], detail: next.outcome));
        out.add(GameEvent(GameEventType.scored, seat: seat.other, detail: 'gift'));
      }
    }
    if (a.op == KdodrivOp.tick) {
      var t = prev;
      for (var k = 0; k < a.n && !t.over; k++) {
        final u = _tick(t);
        if (t.go && u.done) out.add(const GameEvent(GameEventType.missed));
        t = u;
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  /// Public view: the rng stays hidden, and in `ready` the challenge does too (for a seat also while its `delay`
  /// holds the challenge back).
  @override
  Map<String, Object?> view(KdodrivState s, Seat? seat) {
    final v = s.toJson()..remove('rng');
    if (seat == null ? s.ready : s.waits(seat)) {
      v['grid'] = const <int>[];
      v['target'] = -1;
      v['count'] = -1;
    }
    return v;
  }

  @override
  HintReason explain(KdodrivState s, KdodrivAction action) {
    if (action.op != KdodrivOp.tap) return HintReason.generic;
    return s.seesGo(action.by!) && action.pick == s.answer ? HintReason.score : HintReason.risk;
  }

  @override
  KdodrivAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const KdodrivAction.timeout(),
    'clock' => KdodrivAction.tick(json['n'] as int),
    final by => KdodrivAction.tap(Seat.fromId(by as String), json['pick'] as int),
  };

  @override
  Map<String, Object?> actionToJson(KdodrivAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KdodrivState s) => s.toJson();
}
