import 'package:mg_physics/mg_physics.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/bowling.md, version 3 (per-seat ball radius since 3): two seats take turns by whole frames, `frames` frames each, every seat
/// on its own lane state (GTT v1 state shape) with its own rng. The roll, its scatter and the physics are the
/// vendored GTT functions (rules.dart); the frame logic is GTT's with the last frame at `frames` instead of 10.
/// Pure Dart: no Flutter here.

/// Seat B's lane rng starts from `seed XOR bowlingSeatBSalt` (seat A's from the seed, as in GTT).
const bowlingSeatBSalt = 0x2545F491;

/// The config JSON of a game from tuning.yaml: people roll with `human_level` scatter unless [levelA] / [levelB].
/// [ballRA] / [ballRB]: the ball radius of each seat's rolls (version 3, "Fér hra" 8.4), default `ball_r`.
Map<String, Object?> bowlingConfigJson(TuningGamesBowling t, {int? levelA, int? levelB, int? ballRA, int? ballRB}) => {
  'laneW': t.laneW,
  'headY': t.headY,
  'pinDx': t.pinDx,
  'pinDy': t.pinDy,
  'ballR': t.ballR,
  'ballM': t.ballM,
  'pinR': t.pinR,
  'pinM': t.pinM,
  'minSpeed': t.minSpeed,
  'maxSpeed': t.maxSpeed,
  'pinDec': t.pinDec,
  'ePin': t.ePin,
  'eWall': t.eWall,
  'deckY0': t.deckY0,
  'deckY1': t.deckY1,
  'knock': t.knock,
  'maxSteps': t.maxSteps,
  'scatter': [...t.scatter],
  'starScores': [...t.roundStarScores],
  'levelA': levelA ?? t.humanLevel,
  'levelB': levelB ?? t.humanLevel,
  'frames': t.frames,
  'aiTries': [...t.aiTries],
  'aiPowers': [...t.aiPowers],
  'ballRA': ?ballRA,
  'ballRB': ?ballRB,
};

class BowlingV2Config {
  BowlingV2Config.fromJson(Map<String, Object?> j)
    : a = BowlingConfig.fromJson({...j, 'level': j['levelA'], 'ballR': j['ballRA'] ?? j['ballR']}),
      b = BowlingConfig.fromJson({...j, 'level': j['levelB'], 'ballR': j['ballRB'] ?? j['ballR']}),
      frames = j['frames'] as int,
      aiTries = List.unmodifiable((j['aiTries'] as List).cast<int>()),
      aiPowers = List.unmodifiable((j['aiPowers'] as List).cast<int>());

  /// The lane config of each seat (same lane, the seat's scatter level and ball radius).
  final BowlingConfig a, b;
  final int frames;
  final List<int> aiTries, aiPowers;

  BowlingConfig of(Seat s) => s == Seat.a ? a : b;
}

/// Each frame played so far: its rolls and the running total after it; future rolls count 0.
/// The last frame ([frames]) holds all its rolls including the bonus ones (GTT frame 10).
List<({List<int> rolls, int total})> bowlingFrames(List<int> rolls, int frames) {
  int r(int i) => i < rolls.length ? rolls[i] : 0;
  final out = <({List<int> rolls, int total})>[];
  var sum = 0, i = 0;
  for (var f = 0; f < frames && i < rolls.length; f++) {
    final List<int> fr;
    if (f == frames - 1) {
      fr = rolls.sublist(i);
      sum += fr.fold(0, (a, b) => a + b);
      i = rolls.length;
    } else if (r(i) == 10) {
      fr = [10];
      sum += 10 + r(i + 1) + r(i + 2);
      i += 1;
    } else {
      fr = rolls.sublist(i, i + 2 > rolls.length ? rolls.length : i + 2);
      sum += r(i) + r(i + 1) + (r(i) + r(i + 1) == 10 ? r(i + 2) : 0);
      i += 2;
    }
    out.add((rolls: fr, total: sum));
  }
  return out;
}

int bowlingScore(List<int> rolls, int frames) {
  final f = bowlingFrames(rolls, frames);
  return f.isEmpty ? 0 : f.last.total;
}

class BowlingV2State {
  const BowlingV2State({
    required this.config,
    required this.a,
    required this.b,
    required this.turn,
    required this.over,
  });

  final BowlingV2Config config;

  /// The lane of each seat in GTT's state shape; its `over` = the seat has played all its frames.
  final BowlingState a, b;
  final Seat turn;
  final bool over;

  BowlingState lane(Seat s) => s == Seat.a ? a : b;

  Map<String, Object?> toJson() => {'a': a.toJson(), 'b': b.toJson(), 'turn': turn.id, 'over': over};
}

/// `{by: a|b, op: roll, x, aim, power}` or `{by: timeout}`.
class BowlingV2Action {
  const BowlingV2Action.roll(Seat this.by, this.x, this.aim, this.power);
  const BowlingV2Action.timeout() : by = null, x = 0, aim = 0, power = 0;

  /// Null for timeout.
  final Seat? by;
  final int x, aim, power;

  bool get isRoll => by != null;

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': 'roll', 'x': x, 'aim': aim, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is BowlingV2Action && other.by == by && other.x == x && other.aim == aim && other.power == power;

  @override
  int get hashCode => Object.hash(by, x, aim, power);

  @override
  String toString() => toJson().toString();
}

class BowlingV2Result extends TableResult {
  BowlingV2Result(this.scoreA, this.scoreB, this.starScores, this.rollsA, this.rollsB);

  @override
  final int scoreA, scoreB;
  final List<int> starScores, rollsA, rollsB;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  /// Seat A's stars by its own score (GTT `starScores`), only when A won.
  @override
  int get stars {
    if (winner != Seat.a) return 0;
    for (var i = 0; i < 3; i++) {
      if (scoreA >= starScores[i]) return 3 - i;
    }
    return 0;
  }

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'rolls': {'a': rollsA, 'b': rollsB},
  };
}

class BowlingTable extends TableRules<BowlingV2State, BowlingV2Action, BowlingV2Result> {
  @override
  String get id => 'bowling';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  BowlingV2State init(Map<String, Object?> config, int seed) => start(BowlingV2Config.fromJson(config), seed);

  BowlingV2State start(BowlingV2Config c, int seed) => BowlingV2State(
    config: c,
    a: _fresh(Prng(seed).state),
    b: _fresh(Prng((seed ^ bowlingSeatBSalt) & 0xFFFFFFFF).state),
    turn: Seat.a,
    over: false,
  );

  static BowlingState _fresh(int rng) => BowlingState(
    frame: 1,
    roll: 1,
    standing: List.unmodifiable(List.filled(10, true)),
    rolls: const [],
    score: 0,
    lastKnocked: 0,
    over: false,
    rng: rng,
  );

  @override
  Seat? toMove(BowlingV2State s) => s.over ? null : s.turn;

  /// The rolls the AI tries (and the soak picks from): start x and aim over the pin columns, `aiPowers`.
  /// Any roll within GTT's limits is legal; this is a representative list.
  @override
  List<BowlingV2Action> legalActions(BowlingV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config.a, mid = c.laneW ~/ 2;
    return [
      for (var dx = -2; dx <= 2; dx++)
        for (var j = -3; j <= 3; j++)
          for (final p in s.config.aiPowers) BowlingV2Action.roll(seat, mid + dx * c.pinDx, mid + j * c.pinDx, p),
    ];
  }

  bool _legal(BowlingConfig c, BowlingV2Action a) =>
      a.x >= c.ballR && a.x <= c.laneW - c.ballR && a.power >= 1 && a.power <= 100;

  @override
  BowlingV2State apply(BowlingV2State s, BowlingV2Action action) {
    if (s.over) throw IllegalAction(id, action.toJson());
    final seat = action.by;
    if (seat == null) return BowlingV2State(config: s.config, a: s.a, b: s.b, turn: s.turn, over: true);
    final c = s.config.of(seat);
    if (seat != s.turn || !_legal(c, action)) throw IllegalAction(id, action.toJson());
    final prev = s.lane(seat);
    final lane = _roll(c, s.config.frames, prev, action);
    final passes = lane.over || lane.frame != prev.frame;
    final a = seat == Seat.a ? lane : s.a, b = seat == Seat.b ? lane : s.b;
    return BowlingV2State(
      config: s.config,
      a: a,
      b: b,
      turn: passes && !s.lane(seat.other).over ? seat.other : seat,
      over: a.over && b.over,
    );
  }

  /// GTT's `apply` for one roll on one lane, the last frame being [frames].
  BowlingState _roll(BowlingConfig c, int frames, BowlingState s, BowlingV2Action a) {
    final v = withRng(s.rng, (p) => rollVelocity(c, a.x, a.aim, a.power, p));
    final fell = simulateRoll(c, s.standing, a.x, v.value);
    final k = fell.where((f) => f).length;
    var standing = [for (var i = 0; i < 10; i++) s.standing[i] && !fell[i]];
    final rolls = [...s.rolls, k];
    var frame = s.frame, roll = s.roll;
    var over = false;
    if (frame < frames) {
      if ((roll == 1 && k == 10) || roll == 2) {
        frame += 1;
        roll = 1;
        standing = List.filled(10, true);
      } else {
        roll = 2;
      }
    } else {
      if (standing.every((st) => !st)) standing = List.filled(10, true);
      final f = rolls.sublist(rolls.length - roll);
      if (roll == 1) {
        roll = 2;
      } else if (roll == 2 && (f[0] == 10 || f[0] + f[1] == 10)) {
        roll = 3;
      } else {
        over = true;
      }
    }
    return BowlingState(
      frame: frame,
      roll: roll,
      standing: List.unmodifiable(standing),
      rolls: List.unmodifiable(rolls),
      score: bowlingScore(rolls, frames),
      lastKnocked: k,
      over: over,
      rng: v.rng,
    );
  }

  /// Pins [a] would knock without scatter (the AI's and the hint's estimate).
  int predict(BowlingV2State s, BowlingV2Action a) {
    final c = s.config.of(a.by!);
    final lane = s.lane(a.by!);
    final n = normalizedAim(a.x, 0, a.aim, c.headY)!;
    final sp = c.minSpeed + trunc((c.maxSpeed - c.minSpeed) * a.power, 100);
    final v = shotVelocity(a.x, 0, n.x, n.y, sp)!;
    return simulateRoll(c, lane.standing, a.x, v).where((f) => f).length;
  }

  /// Tries `aiTries[level − 1]` rolls of [legalActions] (all in order when the budget covers them, else drawn
  /// with [ai]) and takes the one that knocks the most pins without scatter; ties go to the earlier legal roll.
  @override
  BowlingV2Action aiAction(BowlingV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    final budget = s.config.aiTries[level - 1];
    final all = budget >= legal.length;
    final order = all
        ? [for (var i = 0; i < legal.length; i++) i]
        : [for (var n = 0; n < budget; n++) ai.nextInt(legal.length)];
    final standing = s.lane(seat).standing.where((p) => p).length;
    var best = -1, bestK = -1;
    for (final i in order) {
      final k = predict(s, legal[i]);
      if (k > bestK || (k == bestK && i < best)) {
        best = i;
        bestK = k;
      }
      if (all && k == standing) break;
    }
    return legal[best];
  }

  @override
  BowlingV2Result? result(BowlingV2State s) =>
      s.over ? BowlingV2Result(s.a.score, s.b.score, s.config.a.starScores, s.a.rolls, s.b.rolls) : null;

  @override
  List<GameEvent> events(BowlingV2State prev, BowlingV2Action action, BowlingV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null) {
      final before = prev.lane(seat), after = next.lane(seat);
      final up = before.standing.where((p) => p).length;
      final k = after.lastKnocked;
      // Which pins fell is known when all went down or the frame goes on; a finished frame resets them.
      final fell = [
        for (var i = 0; i < 10; i++)
          if (before.standing[i] && (k == up || (after.frame == before.frame && !after.standing[i]))) i,
      ];
      if (k == 0) {
        out.add(GameEvent(GameEventType.missed, seat: seat));
      } else {
        final kind = k < up ? '' : (up == 10 ? 'strike' : 'spare');
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: fell, detail: kind));
        final r = after.rolls;
        if (kind == 'strike' && r.length >= 2 && r[r.length - 2] == 10) {
          var n = 0;
          for (var i = r.length - 1; i >= 0 && r[i] == 10; i--) {
            n++;
          }
          out.add(GameEvent(GameEventType.streak, seat: seat, detail: '$n'));
        }
      }
      final o = seat.other;
      if (prev.lane(seat).score < prev.lane(o).score &&
          after.score > next.lane(o).score &&
          prev.lane(o).rolls.isNotEmpty) {
        out.add(GameEvent(GameEventType.comeback, seat: seat));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (seat != null && next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  @override
  HintReason explain(BowlingV2State s, BowlingV2Action action) {
    if (!action.isRoll) return HintReason.generic;
    final up = s.lane(action.by!).standing.where((p) => p).length;
    return predict(s, action) == up ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(BowlingV2State s, Seat? seat) {
    final j = s.toJson();
    for (final k in ['a', 'b']) {
      j[k] = {...(j[k]! as Map<String, Object?>)}..remove('rng');
    }
    return j;
  }

  @override
  BowlingV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const BowlingV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    if (json['op'] != 'roll') throw IllegalAction(id, json);
    return BowlingV2Action.roll(seat, json['x'] as int, json['aim'] as int, json['power'] as int);
  }

  @override
  Map<String, Object?> actionToJson(BowlingV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(BowlingV2State s) => s.toJson();

  /// Body positions (ball, then pins 1–10) every [every] steps of [action]'s roll, for the UI to play back.
  /// Same velocity and simulation as [apply]; the state is not changed.
  List<List<({int x, int y, bool on})>> trace(BowlingV2State s, BowlingV2Action action, int every) {
    final seat = action.by!;
    final c = s.config.of(seat), lane = s.lane(seat);
    final v = withRng(lane.rng, (p) => rollVelocity(c, action.x, action.aim, action.power, p));
    final frames = <List<({int x, int y, bool on})>>[];
    List<({int x, int y, bool on})> snap(List<Body> bs) => [for (final b in bs) (x: b.x, y: b.y, on: b.on)];
    var n = 0;
    simulateRoll(
      c,
      lane.standing,
      action.x,
      v.value,
      onStep: (bs) {
        if (n++ % every == 0) frames.add(snap(bs));
      },
    );
    return frames;
  }
}
