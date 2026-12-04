import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/sirky.md, version 2: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class SirkyV2State {
  const SirkyV2State(this.inner);

  final SirkyState inner;

  Seat get turn => _seatOf(inner.turn);
  Seat get starter => _seatOf(inner.starter);
  bool get over => inner.over;

  /// Matches left on the table.
  int get left => inner.left;
  int get round => inner.round;

  /// Rounds won by [s].
  int rounds(Seat s) => inner.score(_sideOf(s));

  Map<String, Object?> toJson() => {
    'left': inner.left,
    'turn': turn.id,
    'starter': starter.id,
    'round': inner.round,
    'a': inner.player,
    'b': inner.ai,
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by: a|b, take}` or `{by: timeout}`.
class SirkyV2Action {
  const SirkyV2Action(Seat this.by, this.take);
  const SirkyV2Action.timeout() : by = null, take = 0;

  /// Null for timeout.
  final Seat? by;
  final int take;

  bool get isTake => by != null;

  SirkyAction get inner => by == null ? const SirkyAction.timeout() : SirkyAction(_sideOf(by!), take);

  static SirkyV2Action fromInner(SirkyAction a, {Seat? as}) =>
      a.by == 'timeout' ? const SirkyV2Action.timeout() : SirkyV2Action(as ?? _seatOf(a.by), a.take);

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'take': take};

  @override
  bool operator ==(Object other) => other is SirkyV2Action && other.by == by && other.take == take;

  @override
  int get hashCode => Object.hash(by, take);

  @override
  String toString() => toJson().toString();
}

class SirkyV2Result extends TableResult {
  SirkyV2Result(this.inner);

  final SirkyResult inner;

  /// v2: a tie (only after timeout) is a draw; GTT gave it to `ai`.
  @override
  Seat? get winner => inner.player == inner.ai ? null : _seatOf(inner.winner);
  @override
  int get scoreA => inner.player;
  @override
  int get scoreB => inner.ai;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => baseJson();
}

class SirkyTable extends TableRules<SirkyV2State, SirkyV2Action, SirkyV2Result> {
  final rules = SirkyRules();

  @override
  String get id => 'sirky';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  SirkyConfig? _config;
  SirkyConfig get config => _config ?? (throw StateError('sirky: init first'));

  @override
  SirkyV2State init(Map<String, Object?> config, int seed) {
    _config = SirkyConfig.fromJson(config);
    return SirkyV2State(rules.init(config, seed));
  }

  /// Starts from a config object (the UI reads tuning.yaml).
  SirkyV2State start(SirkyConfig c, int seed) {
    _config = c;
    return SirkyV2State(rules.start(c, seed));
  }

  /// Most matches the seat to move may take now.
  int maxTake(SirkyV2State s) => config.maxTake < s.left ? config.maxTake : s.left;

  @override
  Seat? toMove(SirkyV2State s) => s.over ? null : s.turn;

  @override
  List<SirkyV2Action> legalActions(SirkyV2State s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final a in rules.legalActions(s.inner)) SirkyV2Action.fromInner(a)];

  @override
  SirkyV2State apply(SirkyV2State s, SirkyV2Action action) {
    try {
      return SirkyV2State(rules.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's AI only reads `left` and `turn`, so it plays either seat as it is.
  @override
  SirkyV2Action aiAction(SirkyV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return SirkyV2Action.fromInner(rules.aiAction(s.inner, level, ai), as: seat);
  }

  @override
  SirkyV2Result? result(SirkyV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : SirkyV2Result(r);
  }

  /// True when the move ended a round (the mover took the last match).
  bool roundEnded(SirkyV2State prev, SirkyV2State next) =>
      next.rounds(Seat.a) + next.rounds(Seat.b) > prev.rounds(Seat.a) + prev.rounds(Seat.b);

  @override
  List<GameEvent> events(SirkyV2State prev, SirkyV2Action action, SirkyV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    if (by != null) {
      out.add(
        GameEvent(
          GameEventType.moved,
          seat: by,
          pieces: [action.take],
          cells: [for (var i = prev.left - action.take; i < prev.left; i++) i],
        ),
      );
      if (roundEnded(prev, next)) {
        final winner = by.other;
        final won = next.rounds(winner);
        out
          ..add(GameEvent(GameEventType.missed, seat: by, detail: 'last'))
          ..add(GameEvent(GameEventType.scored, seat: winner, pieces: [won]));
        if (!next.over && won == config.roundsToWin - 1) out.add(GameEvent(GameEventType.nearWin, seat: winner));
      } else if (next.left == 1) {
        out.add(GameEvent(GameEventType.threatened, seat: by, cells: const [0]));
      }
    }
    if (next.over) {
      final r = result(next)!;
      out.add(r.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: r.winner));
    } else if (by != null) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// A take that leaves the opponent a losing pile: `threat` when one match is left, else `safe`.
  @override
  HintReason explain(SirkyV2State s, SirkyV2Action action) {
    if (!action.isTake) return HintReason.generic;
    final rest = s.left - action.take;
    if (rest == 1) return HintReason.threat;
    if (rest > 1 && (rest - 1) % (config.maxTake + 1) == 0) return HintReason.safe;
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(SirkyV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  SirkyV2Action actionFromJson(Map<String, Object?> json) => json['by'] == 'timeout'
      ? const SirkyV2Action.timeout()
      : SirkyV2Action(Seat.fromId(json['by'] as String), json['take'] as int);

  @override
  Map<String, Object?> actionToJson(SirkyV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(SirkyV2State s) => s.toJson();
}
