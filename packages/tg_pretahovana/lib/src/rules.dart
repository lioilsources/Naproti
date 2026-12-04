import 'package:table_api/table_api.dart';

/// Přetahovaná, specs/games/pretahovana.md version 1. Pure Dart: no Flutter here (a test checks it).

class PretahovanaConfig {
  const PretahovanaConfig({
    this.goal = 24,
    this.windowTicks = 4,
    this.cap = 2,
    this.gameTicks = 600,
    this.nearPct = 75,
    this.comebackPct = 50,
    this.starPct = 50,
    this.pull = const [1, 1],
  });

  factory PretahovanaConfig.fromJson(Map<String, Object?> j) => PretahovanaConfig(
    goal: j['goal'] as int? ?? 24,
    windowTicks: j['windowTicks'] as int? ?? 4,
    cap: j['cap'] as int? ?? 2,
    gameTicks: j['gameTicks'] as int? ?? 600,
    nearPct: j['nearPct'] as int? ?? 75,
    comebackPct: j['comebackPct'] as int? ?? 50,
    starPct: j['starPct'] as int? ?? 50,
    pull: (j['pull'] as List?)?.cast<int>() ?? const [1, 1],
  );

  /// Net pulls from the centre to a seat's line.
  final int goal;

  /// Ticks of one pull window; taps are settled at its end.
  final int windowTicks;

  /// Taps of one seat counted per window (anti machine-gun); more are ignored.
  final int cap;

  /// Length of the game in ticks; then the closer side wins.
  final int gameTicks;
  final int nearPct, comebackPct, starPct;

  /// Pull strength per counted tap of seats A and B (handicap, M5).
  final List<int> pull;

  int pullOf(Seat s) => pull[s == Seat.a ? 0 : 1];

  Map<String, Object?> toJson() => {
    'goal': goal,
    'windowTicks': windowTicks,
    'cap': cap,
    'gameTicks': gameTicks,
    'nearPct': nearPct,
    'comebackPct': comebackPct,
    'starPct': starPct,
    'pull': pull,
  };
}

class PretahovanaState {
  const PretahovanaState({
    required this.config,
    required this.rope,
    required this.tapsA,
    required this.tapsB,
    required this.pullsA,
    required this.pullsB,
    required this.worstA,
    required this.worstB,
    required this.tick,
    required this.over,
  });

  final PretahovanaConfig config;

  /// Where the rope's ribbon is: 0 = centre, + towards A's line, − towards B's; |rope| ≤ goal.
  final int rope;

  /// Counted taps of the current window (≤ cap).
  final int tapsA, tapsB;

  /// Pulls of the whole game (counted taps × pull strength).
  final int pullsA, pullsB;

  /// The deepest the seat was behind since it last led (for `comeback`).
  final int worstA, worstB;
  final int tick;
  final bool over;

  int tapsOf(Seat s) => s == Seat.a ? tapsA : tapsB;
  int pullsOf(Seat s) => s == Seat.a ? pullsA : pullsB;
  int worstOf(Seat s) => s == Seat.a ? worstA : worstB;

  /// The rope as seen by [s]: + means towards its own line.
  int ropeFor(Seat s) => s == Seat.a ? rope : -rope;

  /// Ticks left of the game.
  int get ticksLeft => config.gameTicks > tick ? config.gameTicks - tick : 0;

  Map<String, Object?> toJson() => {
    'rope': rope,
    'taps': {'a': tapsA, 'b': tapsB},
    'pulls': {'a': pullsA, 'b': pullsB},
    'worst': {'a': worstA, 'b': worstB},
    'tick': tick,
    'over': over,
  };
}

enum PretahovanaOp { tap, tick, timeout }

/// `{by: a|b, op: tap}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class PretahovanaAction {
  const PretahovanaAction.tap(Seat this.by) : op = PretahovanaOp.tap, n = 0;
  const PretahovanaAction.tick(this.n) : by = null, op = PretahovanaOp.tick;
  const PretahovanaAction.timeout() : by = null, op = PretahovanaOp.timeout, n = 0;

  final Seat? by;
  final PretahovanaOp op;
  final int n;

  Map<String, Object?> toJson() => switch (op) {
    PretahovanaOp.tap => {'by': by!.id, 'op': 'tap'},
    PretahovanaOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    PretahovanaOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) => other is PretahovanaAction && other.by == by && other.op == op && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, n);

  @override
  String toString() => toJson().toString();
}

class PretahovanaResult extends TableResult {
  PretahovanaResult(this.rope, this.scoreA, this.scoreB, this.goal, this.starPct);

  final int rope, goal, starPct;
  @override
  final int scoreA, scoreB;

  @override
  Seat? get winner => rope == 0 ? null : (rope > 0 ? Seat.a : Seat.b);

  @override
  int get stars {
    if (rope < 0) return 0;
    if (rope == 0) return 1;
    if (rope >= goal) return 3;
    return rope * 100 >= starPct * goal ? 2 : 1;
  }

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rope': rope};
}

class PretahovanaRules extends TableRules<PretahovanaState, PretahovanaAction, PretahovanaResult> {
  @override
  String get id => 'pretahovana';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  PretahovanaState init(Map<String, Object?> config, int seed) {
    final c = PretahovanaConfig.fromJson(config);
    if (c.goal < 1 || c.windowTicks < 1 || c.cap < 1 || c.gameTicks < 1 || c.pull.length != 2) {
      throw ArgumentError.value(config, 'config');
    }
    return PretahovanaState(
      config: c,
      rope: 0,
      tapsA: 0,
      tapsB: 0,
      pullsA: 0,
      pullsB: 0,
      worstA: 0,
      worstB: 0,
      tick: 0,
      over: false,
    );
  }

  @override
  Seat? toMove(PretahovanaState s) => null;

  @override
  List<PretahovanaAction> legalActions(PretahovanaState s, Seat seat) =>
      s.over ? const [] : [PretahovanaAction.tap(seat)];

  @override
  PretahovanaState apply(PretahovanaState s, PretahovanaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case PretahovanaOp.timeout:
        return _copy(s, over: true);
      case PretahovanaOp.tap:
        final seat = a.by!;
        if (s.tapsOf(seat) >= s.config.cap) return s;
        return _copy(s, tapsA: seat == Seat.a ? s.tapsA + 1 : null, tapsB: seat == Seat.b ? s.tapsB + 1 : null);
      case PretahovanaOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        var t = s;
        for (var k = 0; k < a.n && !t.over; k++) {
          t = _tick(t);
        }
        return t;
    }
  }

  /// One tick: at the end of a window (or of the game) the counted taps pull the rope.
  PretahovanaState _tick(PretahovanaState s) {
    final c = s.config;
    final tick = s.tick + 1;
    if (tick % c.windowTicks != 0 && tick < c.gameTicks) return _copy(s, tick: tick);
    final pa = s.tapsA * c.pullOf(Seat.a), pb = s.tapsB * c.pullOf(Seat.b);
    final rope = (s.rope + pa - pb).clamp(-c.goal, c.goal);
    var worstA = rope < 0 && -rope > s.worstA ? -rope : s.worstA;
    var worstB = rope > 0 && rope > s.worstB ? rope : s.worstB;
    if (rope > 0) worstA = 0;
    if (rope < 0) worstB = 0;
    return PretahovanaState(
      config: c,
      rope: rope,
      tapsA: 0,
      tapsB: 0,
      pullsA: s.pullsA + pa,
      pullsB: s.pullsB + pb,
      worstA: worstA,
      worstB: worstB,
      tick: tick,
      over: rope.abs() >= c.goal || tick >= c.gameTicks,
    );
  }

  PretahovanaState _copy(PretahovanaState s, {int? tapsA, int? tapsB, int? tick, bool? over}) => PretahovanaState(
    config: s.config,
    rope: s.rope,
    tapsA: tapsA ?? s.tapsA,
    tapsB: tapsB ?? s.tapsB,
    pullsA: s.pullsA,
    pullsB: s.pullsB,
    worstA: s.worstA,
    worstB: s.worstB,
    tick: tick ?? s.tick,
    over: over ?? s.over,
  );

  /// The guide taps; how often is up to the UI (spec "AI"). No search, budget 0.
  @override
  PretahovanaAction aiAction(PretahovanaState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return PretahovanaAction.tap(seat);
  }

  @override
  PretahovanaResult? result(PretahovanaState s) =>
      s.over ? PretahovanaResult(s.rope, s.pullsA, s.pullsB, s.config.goal, s.config.starPct) : null;

  /// True when the rope is in [seat]'s near zone (its line is close).
  bool near(PretahovanaState s, Seat seat) => s.ropeFor(seat) * 100 >= s.config.nearPct * s.config.goal;

  @override
  List<GameEvent> events(PretahovanaState prev, PretahovanaAction a, PretahovanaState next) {
    final out = <GameEvent>[];
    final c = next.config;
    for (final seat in Seat.values) {
      if (prev.ropeFor(seat) <= 0 && next.ropeFor(seat) > 0 && prev.worstOf(seat) * 100 >= c.comebackPct * c.goal) {
        out.add(GameEvent(GameEventType.comeback, seat: seat, detail: '${prev.worstOf(seat)}'));
      }
    }
    for (final seat in Seat.values) {
      if (!next.over && near(next, seat) && !near(prev, seat)) out.add(GameEvent(GameEventType.nearWin, seat: seat));
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  /// Nothing is hidden.
  @override
  Map<String, Object?> view(PretahovanaState s, Seat? seat) => s.toJson();

  @override
  PretahovanaAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const PretahovanaAction.timeout(),
    'clock' => PretahovanaAction.tick(json['n'] as int),
    final by => PretahovanaAction.tap(Seat.fromId(by as String)),
  };

  @override
  Map<String, Object?> actionToJson(PretahovanaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PretahovanaState s) => s.toJson();
}
