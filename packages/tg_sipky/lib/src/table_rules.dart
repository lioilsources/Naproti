import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/sipky.md, version 2: the vendored GTT board and AI target (rules.dart, version 1) behind contract v2.
/// Both seats throw alike; how far a dart strays is per seat in the config (`scatterA`, `scatterB`), so the guide's
/// level 1–5 and a handicap are config, not part of the action. GTT's `player` is seat A, `ai` is seat B.
/// Pure Dart: no Flutter here.

class SipkyV2Config {
  const SipkyV2Config({
    required this.start,
    required this.maxRounds,
    required this.scatterA,
    required this.scatterB,
    required this.starDarts,
  });

  /// The table game: `table_start` (101) and `table_star_darts`; [scatterA] and [scatterB] come from the seat modes.
  factory SipkyV2Config.fromTuning(TuningGamesSipky t, {required int scatterA, required int scatterB}) => SipkyV2Config(
    start: t.tableStart,
    maxRounds: t.maxRounds,
    scatterA: scatterA,
    scatterB: scatterB,
    starDarts: List.unmodifiable(t.tableStarDarts),
  );

  factory SipkyV2Config.fromJson(Map<String, Object?> j) => SipkyV2Config(
    start: j['start'] as int,
    maxRounds: j['maxRounds'] as int,
    scatterA: j['scatterA'] as int,
    scatterB: j['scatterB'] as int,
    starDarts: List.unmodifiable((j['starDarts'] as List).cast<int>()),
  );

  final int start, maxRounds, scatterA, scatterB;
  final List<int> starDarts;

  int scatterOf(Seat s) => s == Seat.a ? scatterA : scatterB;
}

class SipkyV2State {
  const SipkyV2State({
    required this.a,
    required this.b,
    required this.turn,
    required this.dart,
    required this.turnStart,
    required this.dartsA,
    required this.dartsB,
    required this.round,
    required this.lastHit,
    required this.hits,
    required this.over,
    required this.rng,
  });

  /// Remaining scores.
  final int a, b;
  final Seat turn;

  /// 0–2: which dart of the turn comes next.
  final int dart, turnStart, dartsA, dartsB, round;
  final Hit lastHit;

  /// Darts of the turn in progress (cleared when the turn passes).
  final List<Hit> hits;
  final bool over;
  final int rng;

  int left(Seat s) => s == Seat.a ? a : b;
  int darts(Seat s) => s == Seat.a ? dartsA : dartsB;

  SipkyV2State copyWith({
    int? a,
    int? b,
    Seat? turn,
    int? dart,
    int? turnStart,
    int? dartsA,
    int? dartsB,
    int? round,
    Hit? lastHit,
    List<Hit>? hits,
    bool? over,
    int? rng,
  }) => SipkyV2State(
    a: a ?? this.a,
    b: b ?? this.b,
    turn: turn ?? this.turn,
    dart: dart ?? this.dart,
    turnStart: turnStart ?? this.turnStart,
    dartsA: dartsA ?? this.dartsA,
    dartsB: dartsB ?? this.dartsB,
    round: round ?? this.round,
    lastHit: lastHit ?? this.lastHit,
    hits: hits ?? this.hits,
    over: over ?? this.over,
    rng: rng ?? this.rng,
  );

  SipkyV2State withLeft(Seat s, int v) => s == Seat.a ? copyWith(a: v) : copyWith(b: v);

  Map<String, Object?> toJson() => {
    'a': a,
    'b': b,
    'turn': turn.id,
    'dart': dart,
    'turnStart': turnStart,
    'darts': {'a': dartsA, 'b': dartsB},
    'round': round,
    'lastHit': lastHit.toJson(),
    'hits': [for (final h in hits) h.toJson()],
    'over': over,
    'rng': rng,
  };
}

/// `{by: a|b, x, y}` (aim point, board units, y up) or `{by: timeout}`.
class SipkyV2Action {
  const SipkyV2Action(Seat this.by, this.x, this.y);
  const SipkyV2Action.timeout() : by = null, x = 0, y = 0;

  /// Null for timeout.
  final Seat? by;
  final int x, y;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'x': x, 'y': y};

  @override
  bool operator ==(Object other) => other is SipkyV2Action && other.by == by && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(by, x, y);

  @override
  String toString() => toJson().toString();
}

class SipkyV2Result extends TableResult {
  SipkyV2Result(this.s, this.config);

  final SipkyV2State s;
  final SipkyV2Config config;

  @override
  Seat? get winner => s.a == s.b ? null : (s.a < s.b ? Seat.a : Seat.b);

  /// Points thrown off the start.
  @override
  int get scoreA => config.start - s.a;
  @override
  int get scoreB => config.start - s.b;

  @override
  int get stars {
    if (winner != Seat.a) return 0;
    final d = config.starDarts;
    return s.dartsA <= d[0] ? 3 : (s.dartsA <= d[1] ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'left': {'a': s.a, 'b': s.b},
    'darts': {'a': s.dartsA, 'b': s.dartsB},
  };
}

/// Nominal value of an aim point without scatter.
int sipkyAimPoints(int x, int y) => sipkyScoreAt(x, y).points;

class SipkyTable extends TableRules<SipkyV2State, SipkyV2Action, SipkyV2Result> {
  @override
  String get id => 'sipky';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  SipkyV2Config? _config;
  SipkyV2Config get config => _config ?? (throw StateError('sipky: init first'));

  @override
  SipkyV2State init(Map<String, Object?> config, int seed) => start(SipkyV2Config.fromJson(config), seed);

  SipkyV2State start(SipkyV2Config c, int seed) {
    _config = c;
    return SipkyV2State(
      a: c.start,
      b: c.start,
      turn: Seat.a,
      dart: 0,
      turnStart: c.start,
      dartsA: 0,
      dartsB: 0,
      round: 1,
      lastHit: const Hit(0, 0, 0, 0),
      hits: const [],
      over: false,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(SipkyV2State s) => s.over ? null : s.turn;

  /// Throws are continuous ([apply] takes any aim point); this is a representative set: the bull, then the single,
  /// triple and double of every sector in board order. Every AI target is among them.
  @override
  List<SipkyV2Action> legalActions(SipkyV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [
      SipkyV2Action(seat, 0, 0),
      for (final v in sipkySectors)
        for (final r in const [SipkyAim.single, SipkyAim.triple, SipkyAim.double])
          SipkyV2Action(seat, sipkyPointOn(v, r).$1, sipkyPointOn(v, r).$2),
    ];
  }

  @override
  SipkyV2State apply(SipkyV2State s, SipkyV2Action a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return s.copyWith(over: true);
    if (a.by != s.turn) throw IllegalAction(id, a.toJson());
    final c = config;
    final seat = s.turn;
    final sc = c.scatterOf(seat);
    final r = withRng(s.rng, (p) {
      final dx = p.nextInt(2 * sc + 1) - sc;
      final dy = p.nextInt(2 * sc + 1) - sc;
      return (a.x + dx, a.y + dy);
    });
    final (x, y) = r.value;
    final score = sipkyScoreAt(x, y);
    final hit = Hit(x, y, score.points, score.mult);
    final n = s.copyWith(
      rng: r.rng,
      lastHit: hit,
      dartsA: seat == Seat.a ? s.dartsA + 1 : s.dartsA,
      dartsB: seat == Seat.b ? s.dartsB + 1 : s.dartsB,
    );
    final left = s.left(seat) - hit.points;
    if (left < 0) return _endTurn(n.withLeft(seat, s.turnStart));
    if (left == 0) return n.withLeft(seat, 0).copyWith(over: true, hits: [...s.hits, hit]);
    if (s.dart >= 2) return _endTurn(n.withLeft(seat, left));
    return n.withLeft(seat, left).copyWith(dart: s.dart + 1, hits: [...s.hits, hit]);
  }

  SipkyV2State _endTurn(SipkyV2State s) {
    final turn = s.turn.other;
    final n = s.copyWith(dart: 0, turn: turn, turnStart: s.left(turn), hits: const []);
    if (s.turn != Seat.b) return n;
    final round = s.round + 1;
    return n.copyWith(round: round, over: round > config.maxRounds);
  }

  /// GTT's target for the seat's remaining score (no randomness, [ai] unused). The level shows only in the
  /// seat's scatter, which the game puts in the config (`ai_scatter`).
  @override
  SipkyV2Action aiAction(SipkyV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final (x, y) = sipkyAiTarget(s.left(seat));
    return SipkyV2Action(seat, x, y);
  }

  @override
  SipkyV2Result? result(SipkyV2State s) => s.over ? SipkyV2Result(s, config) : null;

  /// True when one dart can finish [left] exactly.
  static bool oneDartFinish(int left) =>
      left == 50 ||
      left == 25 ||
      (left >= 1 && left <= 20) ||
      (left <= 40 && left.isEven) ||
      (left <= 60 && left % 3 == 0);

  @override
  List<GameEvent> events(SipkyV2State prev, SipkyV2Action action, SipkyV2State next) {
    final seat = action.by;
    final out = <GameEvent>[];
    if (seat != null) {
      final h = next.lastHit;
      if (h.points == 0) {
        out.add(GameEvent(GameEventType.missed, seat: seat, detail: 'out'));
      } else {
        final kind = h.points == 50
            ? 'bull'
            : h.mult == 3
            ? 'triple'
            : h.mult == 2
            ? 'double'
            : '';
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [h.points], detail: kind));
      }
      final bust = prev.left(seat) - h.points < 0;
      if (bust) out.add(GameEvent(GameEventType.missed, seat: seat, detail: 'bust'));
      final left = next.left(seat);
      if (!next.over && !bust && left > 0 && oneDartFinish(left) && !oneDartFinish(prev.left(seat))) {
        out.add(GameEvent(GameEventType.nearWin, seat: seat, pieces: [left]));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// `score` when the aim finishes or scores without busting, `risk` when its nominal value would bust.
  @override
  HintReason explain(SipkyV2State s, SipkyV2Action action) {
    if (action.by == null) return HintReason.generic;
    final p = sipkyAimPoints(action.x, action.y);
    final left = s.left(action.by!);
    if (p > left) return HintReason.risk;
    return p > 0 ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(SipkyV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  SipkyV2Action actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const SipkyV2Action.timeout(),
    final by => SipkyV2Action(Seat.fromId(by as String), json['x'] as int, json['y'] as int),
  };

  @override
  Map<String, Object?> actionToJson(SipkyV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(SipkyV2State s) => s.toJson();
}
