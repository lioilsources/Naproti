import 'package:table_api/table_api.dart';

/// Macháček, specs/games/machacek.md version 2. Pure Dart: no Flutter here (a test checks it).

/// Every claim from lowest to highest (spec "Stav"): 31 … 65, doubles 11 … 66, then 21.
const machacekOrder = [31, 32, 41, 42, 43, 51, 52, 53, 54, 61, 62, 63, 64, 65, 11, 22, 33, 44, 55, 66, 21];

/// The rank 0–20 of a roll or claim code; −1 for none (0).
int rankOf(int code) => code == 0 ? -1 : machacekOrder.indexOf(code);

/// The code of two dice: higher die first, so 1 and 2 make 21.
int codeOf(int d1, int d2) => d1 >= d2 ? d1 * 10 + d2 : d2 * 10 + d1;

/// The two dice of [code], higher first.
(int, int) diceOf(int code) => (code ~/ 10, code % 10);

/// How many of the 36 rolls rank at least [rank].
int rollsAtLeast(int rank) {
  var n = 0;
  for (var d1 = 1; d1 <= 6; d1++) {
    for (var d2 = 1; d2 <= 6; d2++) {
      if (rankOf(codeOf(d1, d2)) >= rank) n++;
    }
  }
  return n;
}

enum MachacekPhase { roll, claim, answer, over }

class MachacekConfig {
  const MachacekConfig({
    this.lives = 5,
    this.machacekLoss = 2,
    this.starLives = 3,
    this.aiErrorPct = const [40, 25, 12, 5, 0],
    this.aiBluffPct = const [0, 10, 15, 20, 25],
    this.aiDoubtPermille = const [300, 380, 440, 500, 540],
    this.extraRollsA = 0,
    this.extraRollsB = 0,
  });

  factory MachacekConfig.fromJson(Map<String, Object?> j) {
    const d = MachacekConfig();
    List<int> l(String k, List<int> def) => (j[k] as List?)?.cast<int>() ?? def;
    return MachacekConfig(
      lives: j['lives'] as int? ?? d.lives,
      machacekLoss: j['machacekLoss'] as int? ?? d.machacekLoss,
      starLives: j['starLives'] as int? ?? d.starLives,
      aiErrorPct: l('aiErrorPct', d.aiErrorPct),
      aiBluffPct: l('aiBluffPct', d.aiBluffPct),
      aiDoubtPermille: l('aiDoubtPermille', d.aiDoubtPermille),
      extraRollsA: j['extraRollsA'] as int? ?? 0,
      extraRollsB: j['extraRollsB'] as int? ?? 0,
    );
  }

  final int lives, machacekLoss, starLives;

  /// Extra rolls per held cup of seats A and B ("Fér hra", spec "Config"); 0 without handicap.
  final int extraRollsA, extraRollsB;

  int extraRolls(Seat s) => s == Seat.a ? extraRollsA : extraRollsB;
  bool get hasExtraRolls => extraRollsA > 0 || extraRollsB > 0;
  final List<int> aiErrorPct, aiBluffPct, aiDoubtPermille;

  Map<String, Object?> toJson() => {
    'lives': lives,
    'machacekLoss': machacekLoss,
    'starLives': starLives,
    'aiErrorPct': aiErrorPct,
    'aiBluffPct': aiBluffPct,
    'aiDoubtPermille': aiDoubtPermille,
    if (extraRollsA > 0) 'extraRollsA': extraRollsA,
    if (extraRollsB > 0) 'extraRollsB': extraRollsB,
  };
}

class MachacekState {
  const MachacekState({
    required this.config,
    required this.livesA,
    required this.livesB,
    required this.holder,
    required this.phase,
    required this.roll,
    required this.claim,
    required this.outcome,
    required this.loser,
    required this.turns,
    required this.winner,
    required this.rng,
    this.rerolls = 0,
  });

  final MachacekConfig config;
  final int livesA, livesB;

  /// Extra rolls the holder has used on this cup ("Fér hra"); the cup passing on or a new round clears it.
  final int rerolls;

  /// The holder may still roll again instead of claiming.
  bool get canReroll => phase == MachacekPhase.claim && rerolls < config.extraRolls(holder);

  /// Who has the cup.
  final Seat holder;
  final MachacekPhase phase;

  /// Dice under the cup and the claim to beat as codes; 0 = none.
  final int roll, claim;

  /// `""`, `true`, `lie` or `gave` (spec "Stav").
  final String outcome;
  final Seat? loser;
  final int turns;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  bool get over => phase == MachacekPhase.over;
  int lives(Seat s) => s == Seat.a ? livesA : livesB;

  /// True while the cup is lifted for both (after a doubt, until the next roll).
  bool get revealed => outcome == 'true' || outcome == 'lie';

  MachacekState copy({
    int? livesA,
    int? livesB,
    Seat? holder,
    MachacekPhase? phase,
    int? roll,
    int? claim,
    String? outcome,
    Seat? Function()? loser,
    Seat? Function()? winner,
    int? rng,
    int? rerolls,
  }) => MachacekState(
    config: config,
    livesA: livesA ?? this.livesA,
    livesB: livesB ?? this.livesB,
    holder: holder ?? this.holder,
    phase: phase ?? this.phase,
    roll: roll ?? this.roll,
    claim: claim ?? this.claim,
    outcome: outcome ?? this.outcome,
    loser: loser == null ? this.loser : loser(),
    turns: turns + 1,
    winner: winner == null ? this.winner : winner(),
    rng: rng ?? this.rng,
    rerolls: rerolls ?? this.rerolls,
  );
}

enum MachacekOp { roll, claim, believe, doubt, timeout }

class MachacekAction {
  const MachacekAction(Seat this.by, this.op, [this.v = 0]);
  const MachacekAction.timeout() : by = null, op = MachacekOp.timeout, v = 0;

  final Seat? by;
  final MachacekOp op;

  /// The claimed code (op claim).
  final int v;

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': op.name, if (op == MachacekOp.claim) 'v': v};

  @override
  bool operator ==(Object other) => other is MachacekAction && other.by == by && other.op == op && other.v == v;

  @override
  int get hashCode => Object.hash(by, op, v);

  @override
  String toString() => toJson().toString();
}

class MachacekResult extends TableResult {
  MachacekResult(this.winner, this.livesA, this.livesB, this.turns, this.starLives);

  @override
  final Seat? winner;
  final int livesA, livesB, turns, starLives;

  @override
  int get scoreA => livesA;
  @override
  int get scoreB => livesB;
  @override
  int get stars => switch (winner) {
    Seat.a => livesA >= starLives ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'turns': turns};
}

class MachacekRules extends TableRules<MachacekState, MachacekAction, MachacekResult> {
  @override
  String get id => 'machacek';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  MachacekState init(Map<String, Object?> config, int seed) {
    final c = MachacekConfig.fromJson(config);
    return MachacekState(
      config: c,
      livesA: c.lives,
      livesB: c.lives,
      holder: Seat.a,
      phase: MachacekPhase.roll,
      roll: 0,
      claim: 0,
      outcome: '',
      loser: null,
      turns: 0,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(MachacekState s) => switch (s.phase) {
    MachacekPhase.roll || MachacekPhase.claim => s.holder,
    MachacekPhase.answer => s.holder.other,
    MachacekPhase.over => null,
  };

  @override
  List<MachacekAction> legalActions(MachacekState s, Seat seat) {
    if (toMove(s) != seat) return const [];
    return switch (s.phase) {
      MachacekPhase.roll => [MachacekAction(seat, MachacekOp.roll)],
      MachacekPhase.claim => [
        for (final c in machacekOrder.skip(rankOf(s.claim) + 1)) MachacekAction(seat, MachacekOp.claim, c),
        if (s.canReroll) MachacekAction(seat, MachacekOp.roll),
      ],
      MachacekPhase.answer => [MachacekAction(seat, MachacekOp.believe), MachacekAction(seat, MachacekOp.doubt)],
      MachacekPhase.over => const [],
    };
  }

  @override
  MachacekState apply(MachacekState s, MachacekAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.op == MachacekOp.timeout) {
      final w = s.livesA == s.livesB ? null : (s.livesA > s.livesB ? Seat.a : Seat.b);
      return s.copy(phase: MachacekPhase.over, winner: () => w);
    }
    if (!legalActions(s, a.by!).contains(a)) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case MachacekOp.roll:
        final r = Prng(s.rng);
        final d1 = 1 + r.nextInt(6);
        final d2 = 1 + r.nextInt(6);
        if (s.phase == MachacekPhase.claim) {
          // An extra roll ("Fér hra"): new dice under the same cup, the claim to beat stays.
          return s.copy(roll: codeOf(d1, d2), rng: r.state, rerolls: s.rerolls + 1);
        }
        final fresh = s.outcome.isNotEmpty;
        return s.copy(
          phase: MachacekPhase.claim,
          roll: codeOf(d1, d2),
          claim: fresh ? 0 : s.claim,
          outcome: fresh ? '' : s.outcome,
          loser: fresh ? () => null : null,
          rng: r.state,
        );
      case MachacekOp.claim:
        return s.copy(phase: MachacekPhase.answer, claim: a.v);
      case MachacekOp.believe:
        if (s.claim == 21) return _lose(s, a.by!, 1, 'gave');
        return s.copy(holder: a.by, phase: MachacekPhase.roll, roll: 0, rerolls: 0);
      case MachacekOp.doubt:
        final honest = rankOf(s.roll) >= rankOf(s.claim);
        if (honest) return _lose(s, a.by!, s.claim == 21 ? s.config.machacekLoss : 1, 'true');
        return _lose(s, s.holder, 1, 'lie');
      case MachacekOp.timeout:
        throw IllegalAction(id, a.toJson());
    }
  }

  /// [seat] loses [n] lives; the round ends with [outcome] (spec "Průběh" 6).
  MachacekState _lose(MachacekState s, Seat seat, int n, String outcome) {
    final left = (s.lives(seat) - n).clamp(0, s.config.lives);
    final end = left == 0;
    return s.copy(
      livesA: seat == Seat.a ? left : null,
      livesB: seat == Seat.b ? left : null,
      holder: seat,
      phase: end ? MachacekPhase.over : MachacekPhase.roll,
      outcome: outcome,
      loser: () => seat,
      winner: end ? () => seat.other : null,
      rerolls: 0,
    );
  }

  @override
  MachacekResult? result(MachacekState s) =>
      s.over ? MachacekResult(s.winner, s.livesA, s.livesB, s.turns, s.config.starLives) : null;

  @override
  MachacekAction aiAction(MachacekState s, Seat seat, int level, Prng ai) {
    if (toMove(s) != seat) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return decide(view(s, seat), seat, level, ai, s.config, reroll: s.canReroll);
  }

  /// The AI's choice from the seat's view only (spec "AI"), so it never sees the other seat's dice. With an extra
  /// roll left ([reroll]) a roll that does not beat the claim is rolled again, without using [ai].
  static MachacekAction decide(
    Map<String, Object?> v,
    Seat seat,
    int level,
    Prng ai,
    MachacekConfig c, {
    bool reroll = false,
  }) {
    final phase = MachacekPhase.values.byName(v['phase'] as String);
    final claim = v['claim'] as int;
    final err = c.aiErrorPct[level - 1];
    switch (phase) {
      case MachacekPhase.claim when reroll && rankOf(v['roll'] as int) <= rankOf(claim):
        return MachacekAction(seat, MachacekOp.roll);
      case MachacekPhase.claim:
        final legal = machacekOrder.skip(rankOf(claim) + 1).toList();
        if (ai.nextInt(100) < err) return MachacekAction(seat, MachacekOp.claim, legal[ai.nextInt(legal.length)]);
        final own = rankOf(v['roll'] as int);
        if (own > rankOf(claim)) {
          final bluff = ai.nextInt(100) < c.aiBluffPct[level - 1] && own < machacekOrder.length - 1;
          return MachacekAction(seat, MachacekOp.claim, machacekOrder[bluff ? own + 1 : own]);
        }
        return MachacekAction(seat, MachacekOp.claim, legal.first);
      case MachacekPhase.answer:
        if (ai.nextInt(100) < err) {
          return MachacekAction(seat, ai.nextInt(2) == 0 ? MachacekOp.believe : MachacekOp.doubt);
        }
        final permille = rollsAtLeast(rankOf(claim)) * 1000 ~/ 36;
        return MachacekAction(seat, permille < c.aiDoubtPermille[level - 1] ? MachacekOp.doubt : MachacekOp.believe);
      case MachacekPhase.roll || MachacekPhase.over:
        return MachacekAction(seat, MachacekOp.roll);
    }
  }

  @override
  List<GameEvent> events(MachacekState prev, MachacekAction a, MachacekState next) {
    if (a.op == MachacekOp.timeout) {
      return [
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      ];
    }
    final by = a.by!;
    switch (a.op) {
      case MachacekOp.roll:
        return [GameEvent(GameEventType.rolled, seat: by, detail: prev.phase == MachacekPhase.claim ? 'again' : '')];
      case MachacekOp.claim:
        return [
          GameEvent(GameEventType.moved, seat: by, detail: '${a.v}'),
          GameEvent(GameEventType.turnPassed, seat: by.other),
        ];
      case MachacekOp.believe when next.outcome.isEmpty:
        return [GameEvent(GameEventType.turnPassed, seat: by, detail: 'believe')];
      default:
        final loser = next.loser!;
        final lost = prev.lives(loser) - next.lives(loser);
        return [
          if (a.op == MachacekOp.doubt) GameEvent(GameEventType.bluffCalled, seat: by, detail: next.outcome),
          GameEvent(GameEventType.missed, seat: loser, detail: a.op == MachacekOp.believe ? 'gave' : '$lost'),
          if (next.over) GameEvent(GameEventType.won, seat: next.winner),
          if (!next.over && next.lives(loser) == 1) GameEvent(GameEventType.nearWin, seat: loser.other),
          if (!next.over) GameEvent(GameEventType.turnPassed, seat: loser),
        ];
    }
  }

  @override
  HintReason explain(MachacekState s, MachacekAction action) => switch (action.op) {
    MachacekOp.believe => HintReason.safe,
    MachacekOp.doubt => HintReason.threat,
    _ => HintReason.generic,
  };

  /// The roll a [seat] may know: the holder's own while claiming or answered, both after the cup was lifted.
  static int visibleRoll(MachacekState s, Seat? seat) {
    if (s.revealed) return s.roll;
    final own = seat == s.holder && (s.phase == MachacekPhase.claim || s.phase == MachacekPhase.answer);
    return own ? s.roll : 0;
  }

  @override
  Map<String, Object?> view(MachacekState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..['roll'] = visibleRoll(s, seat);

  @override
  MachacekAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const MachacekAction.timeout();
    return MachacekAction(
      Seat.fromId(json['by'] as String),
      MachacekOp.values.byName(json['op'] as String),
      json['v'] as int? ?? 0,
    );
  }

  @override
  Map<String, Object?> actionToJson(MachacekAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(MachacekState s) => {
    'livesA': s.livesA,
    'livesB': s.livesB,
    'holder': s.holder.id,
    'phase': s.phase.name,
    'roll': s.roll,
    'claim': s.claim,
    'outcome': s.outcome,
    'loser': s.loser?.id ?? '',
    'turns': s.turns,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
    if (s.config.hasExtraRolls) 'rerolls': s.rerolls,
  };
}
