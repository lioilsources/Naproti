import 'dart:math' as math;

import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/krtek.md, version 2: two seats, each whacks its own holes. One shared rng decides every pop-up and
/// a mole pops up in the same hole of both halves at the same tick, so the order is the same for both. With both
/// seats hitting alike this is GTT v1 (rules.dart) exactly. Version 3: `delay` holds a seat's moles back for a few
/// ticks (fair play, 8.4). Pure Dart: no Flutter.

class KrtekV2Config {
  const KrtekV2Config(this.base, {required this.aiMissPct, this.delay = const [0, 0]});

  factory KrtekV2Config.fromJson(Map<String, Object?> j) => KrtekV2Config(
    KrtekConfig.fromJson(j),
    aiMissPct: List.unmodifiable((j['aiMissPct'] as List).cast<int>()),
    delay: List.unmodifiable(((j['delay'] as List?) ?? const [0, 0]).cast<int>()),
  );

  final KrtekConfig base;
  final List<int> aiMissPct;

  /// Ticks a mole of seat A, B stays hidden in its hole after it popped up (fair play, spec v3); 0 = none.
  final List<int> delay;

  int delayOf(Seat s) => delay[s == Seat.a ? 0 : 1];

  /// Ticks a mole is up and visible.
  int get upTicks => base.upTicks[base.level - 1];
}

/// The rules config from the tuning (spec "Config"); [level] is the pace 1–5, [delay] the hidden ticks of seats
/// A and B (fair play).
Map<String, Object?> krtekConfig(TuningGamesKrtek g, int level, {List<int> delay = const [0, 0]}) => {
  'level': level,
  'holes': g.holes,
  'gameTicks': g.gameTicks,
  'firstSpawn': g.firstSpawn,
  'spawnEvery': g.spawnEvery,
  'upTicks': g.upTicks,
  'goldPct': g.goldPct,
  'bombPct': g.bombPct,
  'points': g.points,
  'goldPoints': g.goldPoints,
  'bombPenalty': g.bombPenalty,
  'starScores': g.starScores,
  'aiMissPct': g.aiMissPct,
  'delay': delay,
};

class KrtekV2State {
  const KrtekV2State({
    required this.config,
    required this.tick,
    required this.holesA,
    required this.holesB,
    required this.nextSpawn,
    required this.scoreA,
    required this.scoreB,
    required this.hitsA,
    required this.hitsB,
    required this.missesA,
    required this.missesB,
    required this.over,
    required this.rng,
  });

  final KrtekV2Config config;
  final int tick, nextSpawn, scoreA, scoreB, hitsA, hitsB, missesA, missesB, rng;
  final List<MoleHole> holesA, holesB;
  final bool over;

  List<MoleHole> holesOf(Seat s) => s == Seat.a ? holesA : holesB;
  int scoreOf(Seat s) => s == Seat.a ? scoreA : scoreB;
  int hitsOf(Seat s) => s == Seat.a ? hitsA : hitsB;
  int missesOf(Seat s) => s == Seat.a ? missesA : missesB;

  /// Whether hole [i] of [seat] shows what is in it: a held-back mole (spec v3 `delay`) is still underground.
  bool shown(Seat seat, int i) => holesOf(seat)[i].left <= config.upTicks;

  /// What [seat] sees in hole [i]: empty while the mole is held back.
  MoleHole seen(Seat seat, int i) => shown(seat, i) ? holesOf(seat)[i] : MoleHole.empty;

  /// Holes of [seat] with a visible mole or golden mole (what is worth a whack).
  List<int> targets(Seat seat) => [
    for (var i = 0; i < holesOf(seat).length; i++)
      if (seen(seat, i).kind == 'mole' || seen(seat, i).kind == 'gold') i,
  ];

  /// Ticks left in the game.
  int get ticksLeft => math.max(0, config.base.gameTicks - tick);

  KrtekV2State _seat(Seat s, {required List<MoleHole> holes, required int score, required int hits}) => KrtekV2State(
    config: config,
    tick: tick,
    holesA: s == Seat.a ? holes : holesA,
    holesB: s == Seat.b ? holes : holesB,
    nextSpawn: nextSpawn,
    scoreA: s == Seat.a ? score : scoreA,
    scoreB: s == Seat.b ? score : scoreB,
    hitsA: s == Seat.a ? hits : hitsA,
    hitsB: s == Seat.b ? hits : hitsB,
    missesA: missesA,
    missesB: missesB,
    over: over,
    rng: rng,
  );

  KrtekV2State _over() => KrtekV2State(
    config: config,
    tick: tick,
    holesA: holesA,
    holesB: holesB,
    nextSpawn: nextSpawn,
    scoreA: scoreA,
    scoreB: scoreB,
    hitsA: hitsA,
    hitsB: hitsB,
    missesA: missesA,
    missesB: missesB,
    over: true,
    rng: rng,
  );

  Map<String, Object?> toJson() => {
    'tick': tick,
    'holes': {
      'a': [for (final h in holesA) h.toJson()],
      'b': [for (final h in holesB) h.toJson()],
    },
    'nextSpawn': nextSpawn,
    'score': {'a': scoreA, 'b': scoreB},
    'hits': {'a': hitsA, 'b': hitsB},
    'misses': {'a': missesA, 'b': missesB},
    'over': over,
    'rng': rng,
  };
}

enum KrtekOp { hit, tick, timeout }

/// `{by: a|b, op: hit, hole}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class KrtekV2Action {
  const KrtekV2Action.hit(Seat this.by, this.hole) : op = KrtekOp.hit, n = 0;
  const KrtekV2Action.tick(this.n) : by = null, op = KrtekOp.tick, hole = 0;
  const KrtekV2Action.timeout() : by = null, op = KrtekOp.timeout, hole = 0, n = 0;

  final Seat? by;
  final KrtekOp op;
  final int hole, n;

  Map<String, Object?> toJson() => switch (op) {
    KrtekOp.hit => {'by': by!.id, 'op': 'hit', 'hole': hole},
    KrtekOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    KrtekOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is KrtekV2Action && other.by == by && other.op == op && other.hole == hole && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, hole, n);

  @override
  String toString() => toJson().toString();
}

class KrtekV2Result extends TableResult {
  KrtekV2Result(this.scoreA, this.scoreB, this.starScores, this.hits, this.misses);

  @override
  final int scoreA, scoreB;
  final List<int> starScores;
  final ({int a, int b}) hits, misses;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  /// GTT's stars from seat A's own score (spec "Konec a výsledek").
  @override
  int get stars => scoreA >= starScores[0]
      ? 3
      : scoreA >= starScores[1]
      ? 2
      : scoreA >= starScores[2]
      ? 1
      : 0;

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'hits': {'a': hits.a, 'b': hits.b},
    'misses': {'a': misses.a, 'b': misses.b},
  };
}

class KrtekTable extends TableRules<KrtekV2State, KrtekV2Action, KrtekV2Result> {
  @override
  String get id => 'krtek';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  KrtekV2State init(Map<String, Object?> config, int seed) => start(KrtekV2Config.fromJson(config), seed);

  KrtekV2State start(KrtekV2Config c, int seed) {
    final empty = List<MoleHole>.unmodifiable(List.filled(c.base.holes, MoleHole.empty));
    return KrtekV2State(
      config: c,
      tick: 0,
      holesA: empty,
      holesB: empty,
      nextSpawn: c.base.firstSpawn,
      scoreA: 0,
      scoreB: 0,
      hitsA: 0,
      hitsB: 0,
      missesA: 0,
      missesB: 0,
      over: false,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(KrtekV2State s) => null;

  /// Every hole of the seat while the game runs (a whack into an empty hole is legal and does nothing).
  @override
  List<KrtekV2Action> legalActions(KrtekV2State s, Seat seat) =>
      s.over ? const [] : [for (var i = 0; i < s.config.base.holes; i++) KrtekV2Action.hit(seat, i)];

  @override
  KrtekV2State apply(KrtekV2State s, KrtekV2Action a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case KrtekOp.timeout:
        return s._over();
      case KrtekOp.hit:
        return _hit(s, a.by!, a.hole);
      case KrtekOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        return _ticks(s, a.n);
    }
  }

  KrtekV2State _hit(KrtekV2State s, Seat seat, int hole) {
    final c = s.config.base;
    if (hole < 0 || hole >= c.holes) throw IllegalAction(id, {'by': seat.id, 'op': 'hit', 'hole': hole});
    // A held-back mole is still underground: the whack hits an empty hole (spec v3).
    if (!s.shown(seat, hole)) return s;
    final h = s.holesOf(seat)[hole];
    var score = s.scoreOf(seat), hits = s.hitsOf(seat);
    if (h.kind == 'mole' || h.kind == 'gold') {
      score += h.kind == 'gold' ? c.goldPoints : c.points;
      hits += 1;
    } else if (h.kind == 'bomb') {
      score = math.max(0, score - c.bombPenalty);
    }
    final holes = [...s.holesOf(seat)]..[hole] = MoleHole.empty;
    return s._seat(seat, holes: List.unmodifiable(holes), score: score, hits: hits);
  }

  KrtekV2State _ticks(KrtekV2State s, int n) {
    final c = s.config.base;
    final halves = [
      [...s.holesA],
      [...s.holesB],
    ];
    final misses = [s.missesA, s.missesB];
    var tick = s.tick, nextSpawn = s.nextSpawn, rng = s.rng, over = false;
    for (var k = 0; k < n && !over; k++) {
      tick += 1;
      // 1. Every hole of A, then of B, counts down; a mole that hides unhit is a miss of that seat.
      for (var h = 0; h < 2; h++) {
        final holes = halves[h];
        for (var i = 0; i < holes.length; i++) {
          final x = holes[i];
          if (x.left <= 0) continue;
          if (x.left == 1) {
            if (x.kind == 'mole' || x.kind == 'gold') misses[h] += 1;
            holes[i] = MoleHole.empty;
          } else {
            holes[i] = MoleHole(x.kind, x.left - 1);
          }
        }
      }
      // 2. A pop-up into a hole empty in both halves, the same in both.
      nextSpawn -= 1;
      if (nextSpawn == 0) {
        nextSpawn = c.spawnEvery[c.level - 1];
        final empty = [
          for (var i = 0; i < c.holes; i++)
            if (halves[0][i].kind == '' && halves[1][i].kind == '') i,
        ];
        if (empty.isNotEmpty) {
          final r = withRng(rng, (p) => (hole: empty[p.nextInt(empty.length)], roll: p.nextInt(100)));
          rng = r.rng;
          final bomb = c.bombPct[c.level - 1], roll = r.value.roll;
          final kind = roll < bomb
              ? 'bomb'
              : roll < bomb + c.goldPct
              ? 'gold'
              : 'mole';
          final up = c.upTicks[c.level - 1];
          halves[0][r.value.hole] = MoleHole(kind, up + s.config.delay[0]);
          halves[1][r.value.hole] = MoleHole(kind, up + s.config.delay[1]);
        }
      }
      // 3. The clock ends the game; leftover ticks are dropped.
      if (tick >= c.gameTicks) over = true;
    }
    return KrtekV2State(
      config: s.config,
      tick: tick,
      holesA: List.unmodifiable(halves[0]),
      holesB: List.unmodifiable(halves[1]),
      nextSpawn: nextSpawn,
      scoreA: s.scoreA,
      scoreB: s.scoreB,
      hitsA: s.hitsA,
      hitsB: s.hitsB,
      missesA: misses[0],
      missesB: misses[1],
      over: over,
      rng: rng,
    );
  }

  /// Spec "AI": the UI calls this after the reaction time once a mole shows in the seat's half. With
  /// `aiMissPct[level − 1]` % it whacks a random hole, else the mole that hides first (lowest index on a tie).
  @override
  KrtekV2Action aiAction(KrtekV2State s, Seat seat, int level, Prng ai) {
    final targets = s.targets(seat);
    if (s.over || targets.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (ai.nextInt(100) < s.config.aiMissPct[level - 1]) {
      return KrtekV2Action.hit(seat, ai.nextInt(s.config.base.holes));
    }
    final holes = s.holesOf(seat);
    var best = targets.first;
    for (final i in targets) {
      if (holes[i].left < holes[best].left) best = i;
    }
    return KrtekV2Action.hit(seat, best);
  }

  @override
  KrtekV2Result? result(KrtekV2State s) => s.over
      ? KrtekV2Result(
          s.scoreA,
          s.scoreB,
          s.config.base.starScores,
          (a: s.hitsA, b: s.hitsB),
          (a: s.missesA, b: s.missesB),
        )
      : null;

  /// Spec "Události": a whack scores (`scored`, gold in `detail`) or hits a bomb (`mismatched`), then `comeback`
  /// when the seat took the lead; a tick reports moles that got away (`missed` per seat, count in `detail`);
  /// the end adds `won` or `draw`.
  @override
  List<GameEvent> events(KrtekV2State prev, KrtekV2Action a, KrtekV2State next) {
    final out = <GameEvent>[];
    if (a.op == KrtekOp.hit) {
      final seat = a.by!;
      final kind = prev.seen(seat, a.hole).kind;
      if (kind == 'mole' || kind == 'gold') {
        out.add(GameEvent(GameEventType.scored, seat: seat, cells: [a.hole], detail: kind == 'gold' ? 'gold' : ''));
      } else if (kind == 'bomb') {
        out.add(GameEvent(GameEventType.mismatched, seat: seat, cells: [a.hole], detail: 'bomb'));
      }
      final o = seat.other;
      if (prev.scoreOf(seat) < prev.scoreOf(o) && next.scoreOf(seat) > next.scoreOf(o)) {
        out.add(GameEvent(GameEventType.comeback, seat: seat));
      }
    }
    if (a.op == KrtekOp.tick) {
      for (final seat in Seat.values) {
        final d = next.missesOf(seat) - prev.missesOf(seat);
        if (d > 0) out.add(GameEvent(GameEventType.missed, seat: seat, detail: '$d'));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  /// Nothing is hidden from the other seat; the rng (future pop-ups) is hidden from both.
  @override
  Map<String, Object?> view(KrtekV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  HintReason explain(KrtekV2State s, KrtekV2Action action) {
    if (action.op != KrtekOp.hit) return HintReason.generic;
    return switch (s.seen(action.by!, action.hole).kind) {
      'mole' || 'gold' => HintReason.score,
      'bomb' => HintReason.risk,
      _ => HintReason.generic,
    };
  }

  @override
  KrtekV2Action actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const KrtekV2Action.timeout(),
    'clock' => KrtekV2Action.tick(json['n'] as int),
    final by => KrtekV2Action.hit(Seat.fromId(by as String), json['hole'] as int),
  };

  @override
  Map<String, Object?> actionToJson(KrtekV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KrtekV2State s) => s.toJson();
}
