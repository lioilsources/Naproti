import 'package:table_api/table_api.dart';

import 'slide.dart';

/// Šoupaná, specs/games/soupana.md version 2. Pure Dart: no Flutter here (a test checks it).

List<int> _ints(Object? v, List<int> d) => (v as List?)?.cast<int>() ?? d;

class SoupanaConfig {
  const SoupanaConfig({
    this.rounds = 3,
    this.stones = 4,
    this.extraEnds = 1,
    this.fieldW = 36000,
    this.fieldH = 64000,
    this.zoneY = 20000,
    this.startY = 27000,
    this.stoneR = 1500,
    this.houseR = 9000,
    this.maxSpeed = 700,
    this.dec = 3,
    this.eStone = 900,
    this.maxSteps = 4000,
    this.angleMax = 400,
    this.starMargin = 3,
    this.aiCandidates = const [4, 8, 14, 20, 28],
    this.aiScatterAngle = const [120, 70, 35, 15, 4],
    this.aiScatterPower = const [14, 9, 5, 3, 1],
    this.aiHitPower = 18,
    this.sampleAngles = const [-200, 0, 200],
    this.samplePowers = const [45, 57, 70],
    this.targetA = 1000,
    this.targetB = 1000,
  });

  factory SoupanaConfig.fromJson(Map<String, Object?> j) {
    const d = SoupanaConfig();
    int i(String k, int v) => j[k] as int? ?? v;
    final ts = (j['targetScale'] as Map?) ?? const {};
    return SoupanaConfig(
      rounds: i('rounds', d.rounds),
      stones: i('stones', d.stones),
      extraEnds: i('extraEnds', d.extraEnds),
      fieldW: i('fieldW', d.fieldW),
      fieldH: i('fieldH', d.fieldH),
      zoneY: i('zoneY', d.zoneY),
      startY: i('startY', d.startY),
      stoneR: i('stoneR', d.stoneR),
      houseR: i('houseR', d.houseR),
      maxSpeed: i('maxSpeed', d.maxSpeed),
      dec: i('dec', d.dec),
      eStone: i('eStone', d.eStone),
      maxSteps: i('maxSteps', d.maxSteps),
      angleMax: i('angleMax', d.angleMax),
      starMargin: i('starMargin', d.starMargin),
      aiCandidates: _ints(j['aiCandidates'], d.aiCandidates),
      aiScatterAngle: _ints(j['aiScatterAngle'], d.aiScatterAngle),
      aiScatterPower: _ints(j['aiScatterPower'], d.aiScatterPower),
      aiHitPower: i('aiHitPower', d.aiHitPower),
      sampleAngles: _ints(j['sampleAngles'], d.sampleAngles),
      samplePowers: _ints(j['samplePowers'], d.samplePowers),
      targetA: ts['a'] as int? ?? d.targetA,
      targetB: ts['b'] as int? ?? d.targetB,
    );
  }

  final int rounds, stones, extraEnds, fieldW, fieldH, zoneY, startY, stoneR, houseR;
  final int maxSpeed, dec, eStone, maxSteps, angleMax, starMargin, aiHitPower;
  final List<int> aiCandidates, aiScatterAngle, aiScatterPower, sampleAngles, samplePowers;

  /// Fér hra (8.4): the target of each seat's own stones in per mille of `houseR` (`targetScale: {a, b}`).
  final int targetA, targetB;

  /// The target radius for [seat]'s stones.
  int houseOf(Seat seat) => houseR * (seat == Seat.a ? targetA : targetB) ~/ 1000;

  Map<String, Object?> toJson() => {
    'rounds': rounds,
    'stones': stones,
    'extraEnds': extraEnds,
    'fieldW': fieldW,
    'fieldH': fieldH,
    'zoneY': zoneY,
    'startY': startY,
    'stoneR': stoneR,
    'houseR': houseR,
    'maxSpeed': maxSpeed,
    'dec': dec,
    'eStone': eStone,
    'maxSteps': maxSteps,
    'angleMax': angleMax,
    'starMargin': starMargin,
    'aiCandidates': aiCandidates,
    'aiScatterAngle': aiScatterAngle,
    'aiScatterPower': aiScatterPower,
    'aiHitPower': aiHitPower,
    'sampleAngles': sampleAngles,
    'samplePowers': samplePowers,
    'targetScale': {'a': targetA, 'b': targetB},
  };
}

class SoupanaState {
  const SoupanaState({
    required this.config,
    required this.round,
    required this.thrown,
    required this.starter,
    required this.stones,
    required this.ptsA,
    required this.ptsB,
    required this.ends,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final SoupanaConfig config;

  /// The end being played, from 1; ends past `rounds` are extra ends.
  final int round;

  /// Stones thrown in this end (0 … 2 × stones − 1).
  final int thrown;

  /// The seat throwing first in this end.
  final Seat starter;

  /// Stones on the field, by id.
  final List<Stone> stones;
  final int ptsA, ptsB;

  /// Points of every finished end, `(a, b)`.
  final List<(int, int)> ends;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  Seat get turn => thrown.isEven ? starter : starter.other;
  int pts(Seat s) => s == Seat.a ? ptsA : ptsB;

  /// Stones [seat] still has to throw in this end.
  int left(Seat seat) => config.stones - (thrown + (seat == starter ? 1 : 0)) ~/ 2;

  SoupanaState copy({
    int? round,
    int? thrown,
    Seat? starter,
    List<Stone>? stones,
    int? ptsA,
    int? ptsB,
    List<(int, int)>? ends,
    bool? over,
    Seat? winner,
  }) => SoupanaState(
    config: config,
    round: round ?? this.round,
    thrown: thrown ?? this.thrown,
    starter: starter ?? this.starter,
    stones: stones ?? this.stones,
    ptsA: ptsA ?? this.ptsA,
    ptsB: ptsB ?? this.ptsB,
    ends: ends ?? this.ends,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng,
  );
}

/// `{by, angle, power}` (angle: slope dx/dy in per mille in the thrower's frame, + to its right) or `{by: timeout}`.
class SoupanaAction {
  const SoupanaAction(Seat this.by, this.angle, this.power);
  const SoupanaAction.timeout() : by = null, angle = 0, power = 0;

  final Seat? by;
  final int angle, power;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'angle': angle, 'power': power};

  @override
  bool operator ==(Object other) =>
      other is SoupanaAction && other.by == by && other.angle == angle && other.power == power;

  @override
  int get hashCode => Object.hash(by, angle, power);

  @override
  String toString() => toJson().toString();
}

class SoupanaResult extends TableResult {
  SoupanaResult(this.winner, this.scoreA, this.scoreB, this.starMargin, this.ends);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int starMargin;
  final List<(int, int)> ends;

  @override
  int get stars => switch (winner) {
    Seat.a => scoreA - scoreB >= starMargin ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'ends': [
      for (final (a, b) in ends) [a, b],
    ],
  };
}

class SoupanaRules extends TableRules<SoupanaState, SoupanaAction, SoupanaResult> {
  @override
  String get id => 'soupana';
  @override
  int get specVersion => 2;

  /// TF: turns with physics; the throw is resolved inside [apply], the UI only plays it back.
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  SoupanaState init(Map<String, Object?> config, int seed) => SoupanaState(
    config: SoupanaConfig.fromJson(config),
    round: 1,
    thrown: 0,
    starter: Seat.a,
    stones: const [],
    ptsA: 0,
    ptsB: 0,
    ends: const [],
    over: false,
    winner: null,
    rng: Prng(seed).state,
  );

  @override
  Seat? toMove(SoupanaState s) => s.over ? null : s.turn;

  /// Aim and power are continuous; this is a finite sample (`sampleAngles` × `samplePowers`). [isLegal] decides.
  @override
  List<SoupanaAction> legalActions(SoupanaState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config;
    return [
      for (final a in c.sampleAngles)
        for (final p in c.samplePowers) SoupanaAction(seat, a, p),
    ];
  }

  @override
  bool isLegal(SoupanaState s, Seat seat, SoupanaAction action) =>
      !s.over &&
      seat == s.turn &&
      action.by == seat &&
      action.power >= 1 &&
      action.power <= 100 &&
      action.angle.abs() <= s.config.angleMax;

  /// The stones after [a] (before an end is scored and cleared) and the ids that went off.
  SlideOutcome throwOf(SoupanaState s, SoupanaAction a) => slide(s.config, s.stones, a.by!, s.thrown, a.angle, a.power);

  @override
  SoupanaState apply(SoupanaState s, SoupanaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return s.copy(over: true, winner: _leader(s.ptsA, s.ptsB));
    if (!isLegal(s, a.by!, a)) throw IllegalAction(id, a.toJson());
    final out = throwOf(s, a);
    final thrown = s.thrown + 1;
    if (thrown < 2 * s.config.stones) return s.copy(thrown: thrown, stones: out.stones);
    // The end is over: score it and clear the field. The scorer starts the next end, so the other seat has the
    // last stone; after a blank end the start passes to the other seat.
    final e = endScore(s.config, out.stones);
    final ea = e?.seat == Seat.a ? e!.n : 0, eb = e?.seat == Seat.b ? e!.n : 0;
    final ptsA = s.ptsA + ea, ptsB = s.ptsB + eb;
    final c = s.config;
    final over = (s.round >= c.rounds && ptsA != ptsB) || s.round >= c.rounds + c.extraEnds;
    return SoupanaState(
      config: c,
      round: over ? s.round : s.round + 1,
      thrown: over ? thrown : 0,
      starter: over ? s.starter : (e?.seat ?? s.starter.other),
      stones: over ? out.stones : const [],
      ptsA: ptsA,
      ptsB: ptsB,
      ends: [...s.ends, (ea, eb)],
      over: over,
      winner: over ? _leader(ptsA, ptsB) : null,
      rng: s.rng,
    );
  }

  static Seat? _leader(int a, int b) => a == b ? null : (a > b ? Seat.a : Seat.b);

  @override
  SoupanaAction aiAction(SoupanaState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn || level < 1 || level > 5) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final t = aiThrow(s.config, s.stones, seat, s.thrown, level, ai);
    return SoupanaAction(seat, t.angle, t.power);
  }

  @override
  SoupanaResult? result(SoupanaState s) =>
      s.over ? SoupanaResult(s.winner, s.ptsA, s.ptsB, s.config.starMargin, s.ends) : null;

  /// A throw: `moved` (the stone stays) or `missed` (it went off), `captured` for the other seat's stones knocked
  /// off, after the end's last stone `scored` (detail `end`, `pieces` the scoring stones); then `turnPassed`, or
  /// `won` / `draw` at the end.
  @override
  List<GameEvent> events(SoupanaState prev, SoupanaAction a, SoupanaState next) {
    final out = <GameEvent>[];
    final by = a.by;
    if (by != null) {
      final t = throwOf(prev, a);
      final id = prev.thrown;
      final mine = t.stones.where((st) => st.id == id).firstOrNull;
      out.add(
        mine == null
            ? GameEvent(GameEventType.missed, seat: by, pieces: [id])
            : GameEvent(GameEventType.moved, seat: by, pieces: [id], cells: [mine.x, mine.y]),
      );
      final hit = [
        for (final st in prev.stones)
          if (st.seat != by && t.out.contains(st.id)) st.id,
      ];
      if (hit.isNotEmpty) out.add(GameEvent(GameEventType.captured, seat: by, pieces: hit));
      if (next.ends.length > prev.ends.length) {
        final e = endScore(prev.config, t.stones);
        if (e != null) out.add(GameEvent(GameEventType.scored, seat: e.seat, pieces: e.ids, detail: 'end'));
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

  /// `capture` when the throw knocks off a stone of the other seat, `score` when the seat would then score.
  @override
  HintReason explain(SoupanaState s, SoupanaAction a) {
    final by = a.by;
    if (by == null || !isLegal(s, by, a)) return HintReason.generic;
    final t = throwOf(s, a);
    if (s.stones.any((st) => st.seat != by && t.out.contains(st.id))) return HintReason.capture;
    return endScore(s.config, t.stones)?.seat == by ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(SoupanaState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  SoupanaAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const SoupanaAction.timeout();
    return SoupanaAction(Seat.fromId(json['by'] as String), json['angle'] as int, json['power'] as int);
  }

  @override
  Map<String, Object?> actionToJson(SoupanaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(SoupanaState s) => {
    'round': s.round,
    'thrown': s.thrown,
    'starter': s.starter.id,
    'turn': s.turn.id,
    'stones': [for (final st in s.stones) st.toJson()],
    'pts': {'a': s.ptsA, 'b': s.ptsB},
    'ends': [
      for (final (a, b) in s.ends) [a, b],
    ],
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
