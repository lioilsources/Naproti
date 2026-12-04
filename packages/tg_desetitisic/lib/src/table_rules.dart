import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/desetitisic.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

/// The rules config from the tuning; [junior] plays to `target_junior` with `star_margins_junior` (5.2).
DesetitisicConfig desetitisicConfig(TuningGamesDesetitisic t, {bool junior = false}) => DesetitisicConfig(
  target: junior ? t.targetJunior : t.target,
  maxRounds: t.maxRounds,
  aiBankAt: List.unmodifiable(t.aiBankAt),
  aiErrorPct: List.unmodifiable(t.aiErrorPct),
  starMargins: List.unmodifiable(junior ? t.starMarginsJunior : t.starMargins),
);

class DesetitisicV2State {
  const DesetitisicV2State(this.inner, {this.spare = const [0, 0]});

  final DesetitisicState inner;

  /// Fair play (8.4, version 3): rerolls of a bust each seat has left in its current turn, `[a, b]`.
  final List<int> spare;

  int spareOf(Seat s) => spare[s.index];

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  String get phase => inner.phase;
  List<int> get roll => inner.roll;
  int get dice => inner.dice;
  int get turnScore => inner.turnScore;
  int get round => inner.round;
  bool get lastBust => inner.lastBust;
  int score(Seat s) => inner.score(_sideOf(s));

  Map<String, Object?> toJson() => {
    'a': inner.player,
    'b': inner.ai,
    'turn': turn.id,
    'phase': inner.phase,
    'roll': [...inner.roll],
    'dice': inner.dice,
    'turnScore': inner.turnScore,
    'round': inner.round,
    'lastBust': inner.lastBust,
    'over': inner.over,
    'rng': inner.rng,
    'spare': [...spare],
  };
}

/// `{by, op: roll}`, `{by, op: keep, dice}`, `{by, op: bank}` or `{by: timeout}`.
class DesetitisicV2Action {
  const DesetitisicV2Action.roll(Seat this.by) : op = 'roll', dice = const [];
  const DesetitisicV2Action.bank(Seat this.by) : op = 'bank', dice = const [];
  const DesetitisicV2Action.keep(Seat this.by, this.dice) : op = 'keep';
  const DesetitisicV2Action.timeout() : by = null, op = '', dice = const [];

  /// Null for timeout.
  final Seat? by;
  final String op;

  /// Indices into the roll, ascending (keep only).
  final List<int> dice;

  bool get isRoll => op == 'roll';
  bool get isKeep => op == 'keep';
  bool get isBank => op == 'bank';

  DesetitisicAction get inner => switch (op) {
    'roll' => DesetitisicAction.roll(_sideOf(by!)),
    'bank' => DesetitisicAction.bank(_sideOf(by!)),
    'keep' => DesetitisicAction.keep(_sideOf(by!), dice),
    _ => const DesetitisicAction.timeout(),
  };

  static DesetitisicV2Action fromInner(DesetitisicAction a) {
    if (a.by == 'timeout') return const DesetitisicV2Action.timeout();
    final seat = _seatOf(a.by);
    return switch (a.op) {
      'roll' => DesetitisicV2Action.roll(seat),
      'bank' => DesetitisicV2Action.bank(seat),
      _ => DesetitisicV2Action.keep(seat, a.dice),
    };
  }

  Map<String, Object?> toJson() => switch (op) {
    'keep' => {
      'by': by!.id,
      'op': 'keep',
      'dice': [...dice],
    },
    '' => {'by': 'timeout'},
    _ => {'by': by!.id, 'op': op},
  };

  @override
  bool operator ==(Object other) =>
      other is DesetitisicV2Action &&
      other.by == by &&
      other.op == op &&
      other.dice.length == dice.length &&
      [for (var i = 0; i < dice.length; i++) other.dice[i] == dice[i]].every((x) => x);

  @override
  int get hashCode => Object.hash(by, op, Object.hashAll(dice));

  @override
  String toString() => toJson().toString();
}

class DesetitisicV2Result extends TableResult {
  DesetitisicV2Result(this.inner);

  final DesetitisicResult inner;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);
  @override
  int get scoreA => inner.player;
  @override
  int get scoreB => inner.ai;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => baseJson();
}

/// The values a roll from [prev] threw; for a bust the rules clear `roll`, so the UI and the events recompute it.
List<int> thrownBy(DesetitisicV2State prev) => rollDice(prev.inner.rng, prev.dice).values;

/// True when the roll from [prev] to [next] busted but a spare roll (fair play) kept the turn going.
bool rescued(DesetitisicV2State prev, DesetitisicV2State next) =>
    next.lastBust && !next.over && next.turn == prev.turn && next.spareOf(next.turn) < prev.spareOf(prev.turn);

/// The best value any selection of [roll] scores (0 for none).
int bestValue(List<int> roll) {
  var best = 0;
  for (final sel in selections(roll)) {
    final v = scoreSelection([for (final i in sel) roll[i]])!;
    if (v > best) best = v;
  }
  return best;
}

class DesetitisicTable extends TableRules<DesetitisicV2State, DesetitisicV2Action, DesetitisicV2Result> {
  final rules = DesetitisicRules();

  @override
  String get id => 'desetitisic';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  DesetitisicConfig? _config;
  DesetitisicConfig get config => _config ?? (throw StateError('desetitisic: init first'));

  /// Fair play (8.4): rerolls of a bust per turn for seat A and B (config `extraRolls`, default `[0, 0]`).
  List<int> extraRolls = const [0, 0];

  @override
  DesetitisicV2State init(Map<String, Object?> config, int seed) {
    _config = DesetitisicConfig.fromJson(config);
    extraRolls = List.unmodifiable((config['extraRolls'] as List?)?.cast<int>() ?? const [0, 0]);
    return DesetitisicV2State(rules.init(config, seed), spare: extraRolls);
  }

  /// Starts from a config object (the UI reads tuning.yaml, see [desetitisicConfig]); [extraRolls] per rules seat.
  DesetitisicV2State start(DesetitisicConfig c, int seed, {List<int> extraRolls = const [0, 0]}) {
    _config = c;
    this.extraRolls = List.unmodifiable(extraRolls);
    return DesetitisicV2State(rules.start(c, seed), spare: this.extraRolls);
  }

  /// True when the roll of the seat to move in [s] would bust and it has a spare roll left (fair play).
  bool rescues(DesetitisicV2State s) =>
      s.spareOf(s.turn) > 0 && selections(rollDice(s.inner.rng, s.dice).values).isEmpty;

  @override
  Seat? toMove(DesetitisicV2State s) => s.over ? null : s.turn;

  @override
  List<DesetitisicV2Action> legalActions(DesetitisicV2State s, Seat seat) => s.over || seat != s.turn
      ? const []
      : [for (final a in rules.legalActions(s.inner)) DesetitisicV2Action.fromInner(a)];

  @override
  DesetitisicV2State apply(DesetitisicV2State s, DesetitisicV2Action action) {
    if (action.isRoll && !s.over && action.by == s.turn && (s.phase == 'roll' || s.phase == 'decide') && rescues(s)) {
      // Fair play (spec "Průvodce"): the bust is thrown away, the turn score stays and the same seat rolls again.
      final r = rollDice(s.inner.rng, s.dice);
      return DesetitisicV2State(
        s.inner.copyWith(rng: r.rng, roll: const [], lastBust: true),
        spare: List.unmodifiable([...s.spare]..[s.turn.index] -= 1),
      );
    }
    final DesetitisicState next;
    try {
      next = rules.apply(s.inner, action.inner);
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
    var spare = s.spare;
    if (next.turn != s.inner.turn) {
      // A new turn: the seat now to move gets its spare rolls back.
      final to = _seatOf(next.turn);
      spare = List.unmodifiable([...spare]..[to.index] = extraRolls[to.index]);
    }
    return DesetitisicV2State(next, spare: spare);
  }

  /// GTT's AI decides for the side on turn (`by = turn`, its own banked score), so it plays either seat as is.
  @override
  DesetitisicV2Action aiAction(DesetitisicV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return DesetitisicV2Action.fromInner(rules.aiAction(s.inner, level, ai));
  }

  @override
  DesetitisicV2Result? result(DesetitisicV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : DesetitisicV2Result(r);
  }

  @override
  List<GameEvent> events(DesetitisicV2State prev, DesetitisicV2Action action, DesetitisicV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    var turnEnds = false;
    if (action.isRoll && rescued(prev, next)) {
      // A rescued bust (fair play): the roll shows, nothing is lost, the same seat rolls again.
      final thrown = thrownBy(prev);
      return [
        GameEvent(
          GameEventType.rolled,
          seat: by,
          pieces: thrown,
          cells: [for (var i = 0; i < thrown.length; i++) i],
          detail: 'low',
        ),
        GameEvent(GameEventType.blocked, seat: by, pieces: [prev.turnScore], detail: 'again'),
      ];
    }
    if (action.isRoll) {
      final bust = next.lastBust;
      final thrown = bust ? thrownBy(prev) : next.roll;
      out.add(
        GameEvent(
          GameEventType.rolled,
          seat: by,
          pieces: thrown,
          cells: [for (var i = 0; i < thrown.length; i++) i],
          detail: bust
              ? 'low'
              : bestValue(thrown) >= 1000
              ? 'special'
              : '',
        ),
      );
      if (bust) {
        out.add(GameEvent(GameEventType.missed, seat: by, pieces: [prev.turnScore]));
        turnEnds = true;
      }
    } else if (action.isKeep) {
      out.add(
        GameEvent(
          GameEventType.scored,
          seat: by,
          cells: action.dice,
          pieces: [next.turnScore - prev.turnScore],
          detail: action.dice.length == prev.dice ? 'all' : '',
        ),
      );
    } else if (action.isBank) {
      out.add(GameEvent(GameEventType.scored, seat: by, pieces: [prev.turnScore, next.score(by!)], detail: 'bank'));
      turnEnds = true;
    }
    if (next.over) {
      final r = result(next)!;
      out.add(r.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: r.winner));
    } else if (turnEnds) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  @override
  HintReason explain(DesetitisicV2State s, DesetitisicV2Action action) => switch (action.op) {
    'keep' => HintReason.score,
    'bank' => HintReason.safe,
    _ => HintReason.generic,
  };

  @override
  Map<String, Object?> view(DesetitisicV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  DesetitisicV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const DesetitisicV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'roll' => DesetitisicV2Action.roll(seat),
      'bank' => DesetitisicV2Action.bank(seat),
      'keep' => DesetitisicV2Action.keep(seat, List.unmodifiable((json['dice'] as List).cast<int>())),
      final op => throw IllegalAction(id, {'by': seat.id, 'op': op}),
    };
  }

  @override
  Map<String, Object?> actionToJson(DesetitisicV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(DesetitisicV2State s) => s.toJson();
}
