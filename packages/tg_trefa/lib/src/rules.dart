import 'package:table_api/table_api.dart';

import 'config.dart';

export 'config.dart';

/// Trefa, specs/games/trefa.md version 2. Pure Dart: no Flutter here (a test checks it).

/// A finished round: its target, both rolls and the points each seat took.
class TrefaRound {
  const TrefaRound({required this.target, required this.dice, required this.faces, required this.points});

  static const none = TrefaRound(target: 0, dice: [[], []], faces: [[], []], points: [0, 0]);

  final int target;
  final List<List<int>> dice, faces;
  final List<int> points;

  Map<String, Object?> toJson() => {'target': target, 'dice': dice, 'faces': faces, 'points': points};
}

class TrefaState {
  const TrefaState({
    required this.config,
    required this.target,
    required this.round,
    required this.turn,
    required this.dice,
    required this.faces,
    required this.score,
    required this.last,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final TrefaConfig config;
  final int target, round;
  final Seat turn;

  /// Sides rolled by seat A and B this round (`[]` = not yet) and the faces that came up.
  final List<List<int>> dice, faces;
  final List<int> score;
  final TrefaRound last;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  /// Who rolls first in round [r]: A in even rounds, B in odd ones.
  static Seat starterOf(int r) => r.isEven ? Seat.a : Seat.b;
  Seat get starter => starterOf(round);
  bool rolled(Seat s) => dice[s.index].isNotEmpty;
  int sumOf(Seat s) => faces[s.index].fold(0, (x, y) => x + y);

  TrefaState copyWith({
    int? target,
    int? round,
    Seat? turn,
    List<List<int>>? dice,
    List<List<int>>? faces,
    List<int>? score,
    TrefaRound? last,
    bool? over,
    Seat? winner,
    int? rng,
  }) => TrefaState(
    config: config,
    target: target ?? this.target,
    round: round ?? this.round,
    turn: turn ?? this.turn,
    dice: dice ?? this.dice,
    faces: faces ?? this.faces,
    score: score ?? this.score,
    last: last ?? this.last,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

/// `{by, dice: [sides…]}`: a roll with 1..maxDice different dice, ascending.
class TrefaAction {
  const TrefaAction(this.by, this.dice);

  final Seat by;
  final List<int> dice;

  Map<String, Object?> toJson() => {'by': by.id, 'dice': dice};

  @override
  bool operator ==(Object other) => other is TrefaAction && other.by == by && other.dice.join(',') == dice.join(',');

  @override
  int get hashCode => Object.hash(by, dice.join(','));

  @override
  String toString() => toJson().toString();
}

class TrefaResult extends TableResult {
  TrefaResult(this.winner, this.score, this.rounds);

  @override
  final Seat? winner;
  final List<int> score;
  final int rounds;

  @override
  int get scoreA => score[0];
  @override
  int get scoreB => score[1];
  @override
  int get stars => switch (winner) {
    Seat.a => 3,
    null => 2,
    Seat.b => 1,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rounds': rounds};
}

class TrefaRules extends TableRules<TrefaState, TrefaAction, TrefaResult> {
  @override
  String get id => 'trefa';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  TrefaState init(Map<String, Object?> config, int seed) {
    final c = TrefaConfig.fromJson(config);
    final r = Prng(seed);
    // Small seeds give small first numbers: two draws are thrown away (spec "Průběh").
    r
      ..nextU32()
      ..nextU32();
    final target = c.targetMin + r.nextInt(c.targetSpan);
    return TrefaState(
      config: c,
      target: target,
      round: 0,
      turn: Seat.a,
      dice: const [[], []],
      faces: const [[], []],
      score: const [0, 0],
      last: TrefaRound.none,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(TrefaState s) => s.over ? null : s.turn;

  /// All combos of 1..maxDice different dice from [c]'s pool, by size, then lexicographic (spec "Akce").
  static List<List<int>> combos(TrefaConfig c) {
    final out = <List<int>>[];
    void pick(int from, List<int> cur, int size) {
      if (cur.length == size) {
        out.add(List.unmodifiable(cur));
        return;
      }
      for (var i = from; i < c.pool.length; i++) {
        pick(i + 1, [...cur, c.pool[i]], size);
      }
    }

    for (var k = 1; k <= c.maxDice; k++) {
      pick(0, const [], k);
    }
    return out;
  }

  @override
  List<TrefaAction> legalActions(TrefaState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final d in combos(s.config)) TrefaAction(seat, d)];

  /// True when [dice] is 1..maxDice different pool dice in ascending order.
  static bool validDice(TrefaConfig c, List<int> dice) {
    if (dice.isEmpty || dice.length > c.maxDice) return false;
    for (var i = 0; i < dice.length; i++) {
      if (!c.pool.contains(dice[i]) || (i > 0 && dice[i] <= dice[i - 1])) return false;
    }
    return true;
  }

  /// Points of a sum at [dist] from the target against the other sum at [otherDist] (spec "Průběh" 1–2).
  static int pointsOf(int dist, int otherDist) => dist == 0 ? 2 : (dist < otherDist ? 1 : 0);

  @override
  TrefaState apply(TrefaState s, TrefaAction a) {
    if (s.over || a.by != s.turn || !validDice(s.config, a.dice)) throw IllegalAction(id, a.toJson());
    final r = Prng(s.rng);
    final i = a.by.index;
    var faces = [for (final d in a.dice) 1 + r.nextInt(d)];
    // Fair play (spec "Průvodce"): extra throws of the same dice; the one nearest the target counts (first on a tie).
    int dist(List<int> f) => (f.fold(0, (x, y) => x + y) - s.target).abs();
    for (var k = 0; k < s.config.extraRolls[i]; k++) {
      final again = [for (final d in a.dice) 1 + r.nextInt(d)];
      if (dist(again) < dist(faces)) faces = again;
    }
    final dice = [...s.dice]..[i] = List<int>.unmodifiable(a.dice);
    final allFaces = [...s.faces]..[i] = List<int>.unmodifiable(faces);
    if (!s.rolled(a.by.other)) {
      return s.copyWith(dice: dice, faces: allFaces, turn: a.by.other, rng: r.state);
    }
    // Both rolled: score the round.
    final played = s.copyWith(dice: dice, faces: allFaces);
    final da = (played.sumOf(Seat.a) - s.target).abs(), db = (played.sumOf(Seat.b) - s.target).abs();
    final points = [pointsOf(da, db), pointsOf(db, da)];
    final score = [s.score[0] + points[0], s.score[1] + points[1]];
    final round = s.round + 1;
    final last = TrefaRound(target: s.target, dice: dice, faces: allFaces, points: points);
    final c = s.config;
    final top = score[0] > score[1] ? Seat.a : (score[1] > score[0] ? Seat.b : null);
    final reached = score[0] >= c.goal || score[1] >= c.goal;
    final over = (reached && top != null) || round >= c.maxRounds;
    return TrefaState(
      config: c,
      target: over ? s.target : c.targetMin + r.nextInt(c.targetSpan),
      round: round,
      turn: over ? a.by : TrefaState.starterOf(round),
      dice: const [[], []],
      faces: const [[], []],
      score: score,
      last: last,
      over: over,
      winner: over ? top : null,
      rng: r.state,
    );
  }

  @override
  TrefaResult? result(TrefaState s) => s.over ? TrefaResult(s.winner, s.score, s.round) : null;

  /// Count of each sum of [dice] (index = sum); sums of n dice run from n to the sum of sides.
  static List<int> distribution(List<int> dice) {
    var dist = [1];
    for (final d in dice) {
      final next = List<int>.filled(dist.length + d, 0);
      for (var s = 0; s < dist.length; s++) {
        if (dist[s] == 0) continue;
        for (var f = 1; f <= d; f++) {
          next[s + f] += dist[s];
        }
      }
      dist = next;
    }
    return dist;
  }

  /// The AI's value of [dice] as a fraction `(num, den)` (spec "AI").
  static (int, int) valueOf(TrefaState s, Seat seat, List<int> dice, {required bool aware}) {
    final dist = distribution(dice);
    final other = seat.other;
    final otherDist = aware && s.rolled(other) ? (s.sumOf(other) - s.target).abs() : null;
    var num = 0, den = 0;
    for (var sum = 0; sum < dist.length; sum++) {
      final n = dist[sum];
      if (n == 0) continue;
      final d = (sum - s.target).abs();
      final u = otherDist == null ? -d : pointsOf(d, otherDist) - pointsOf(otherDist, d);
      num += n * u;
      den += n;
    }
    return (num, den);
  }

  @override
  TrefaAction aiAction(TrefaState s, Seat seat, int level, Prng ai) {
    final legal = legalActions(s, seat);
    if (legal.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final l = level.clamp(1, 5);
    if (ai.nextInt(100) < s.config.aiErrorPct[l - 1]) return legal[ai.nextInt(legal.length)];
    final aware = l >= s.config.aiAwareLevel;
    var best = legal.first;
    var (bn, bd) = valueOf(s, seat, best.dice, aware: aware);
    for (final a in legal.skip(1)) {
      final (n, d) = valueOf(s, seat, a.dice, aware: aware);
      if (n * bd > bn * d) {
        (best, bn, bd) = (a, n, d);
      }
    }
    return best;
  }

  /// `score` when [action]'s sum can hit the target exactly, else `generic` (spec "AI").
  @override
  HintReason explain(TrefaState s, TrefaAction action) {
    final max = action.dice.fold(0, (x, y) => x + y);
    return action.dice.length <= s.target && s.target <= max ? HintReason.score : HintReason.generic;
  }

  @override
  List<GameEvent> events(TrefaState prev, TrefaAction a, TrefaState next) {
    final seat = a.by;
    final roundEnded = next.round != prev.round;
    final faces = roundEnded ? next.last.faces[seat.index] : next.faces[seat.index];
    final sum = faces.fold(0, (x, y) => x + y);
    var allHigh = true, allLow = true;
    for (var i = 0; i < faces.length; i++) {
      allHigh &= faces[i] == a.dice[i];
      allLow &= faces[i] == 1;
    }
    final out = <GameEvent>[
      GameEvent(
        GameEventType.rolled,
        seat: seat,
        pieces: a.dice,
        cells: faces,
        detail: allHigh ? 'high' : (allLow ? 'low' : ''),
      ),
      if (sum == prev.target) GameEvent(GameEventType.matched, seat: seat, detail: 'exact'),
    ];
    if (!roundEnded) return out..add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    final points = next.last.points;
    for (final s in Seat.values) {
      final p = points[s.index];
      if (p > 0) out.add(GameEvent(GameEventType.scored, seat: s, pieces: [p], detail: p == 2 ? 'exact' : 'closer'));
    }
    if (points[0] == 0 && points[1] == 0) out.add(const GameEvent(GameEventType.missed, detail: 'tie'));
    final near = prev.config.goal - 1;
    for (final s in Seat.values) {
      if (next.score[s.index] == near && prev.score[s.index] < near) {
        out.add(GameEvent(GameEventType.nearWin, seat: s));
      }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    } else {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  @override
  Map<String, Object?> view(TrefaState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..['goal'] = s.config.goal
    ..['pool'] = s.config.pool
    ..['maxDice'] = s.config.maxDice;

  @override
  TrefaAction actionFromJson(Map<String, Object?> json) {
    final dice = json['dice'];
    if (dice is! List) throw IllegalAction(id, json);
    return TrefaAction(Seat.fromId(json['by'] as String), List<int>.unmodifiable(dice.cast<int>()));
  }

  @override
  Map<String, Object?> actionToJson(TrefaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(TrefaState s) => {
    'target': s.target,
    'round': s.round,
    'turn': s.turn.id,
    'dice': s.dice,
    'faces': s.faces,
    'score': s.score,
    'last': s.last.toJson(),
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
