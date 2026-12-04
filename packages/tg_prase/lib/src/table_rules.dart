import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/prase.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2, plus the
/// extra rolls of "Fér hra" (config `extraRollsA`, `extraRollsB`: a one that does not end the turn) done here.
/// GTT's `player` is seat A, `ai` is seat B. Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class PraseV2State {
  const PraseV2State(this.inner, {this.saved = 0});

  final PraseState inner;

  /// Ones of this turn that an extra roll took back ("Fér hra"): the turn went on with its gain.
  final int saved;

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get turnScore => inner.turnScore;
  int get die => inner.die;
  bool get bust => inner.bust;
  int get round => inner.round;
  int score(Seat s) => inner.score(_sideOf(s));

  Map<String, Object?> toJson() => {
    'a': inner.player,
    'b': inner.ai,
    'turn': turn.id,
    'turnScore': inner.turnScore,
    'die': inner.die,
    'bust': inner.bust,
    'round': inner.round,
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by, op: roll}`, `{by, op: hold}` or `{by: timeout}`.
class PraseV2Action {
  const PraseV2Action.roll(Seat this.by) : op = 'roll';
  const PraseV2Action.hold(Seat this.by) : op = 'hold';
  const PraseV2Action.timeout() : by = null, op = '';

  /// Null for timeout.
  final Seat? by;
  final String op;

  bool get isRoll => op == 'roll';
  bool get isHold => op == 'hold';

  PraseAction get inner => by == null ? const PraseAction.timeout() : PraseAction(_sideOf(by!), op);

  static PraseV2Action fromInner(PraseAction a, {Seat? as}) {
    if (a.by == 'timeout') return const PraseV2Action.timeout();
    final seat = as ?? _seatOf(a.by);
    return a.op == 'roll' ? PraseV2Action.roll(seat) : PraseV2Action.hold(seat);
  }

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': op};

  @override
  bool operator ==(Object other) => other is PraseV2Action && other.by == by && other.op == op;

  @override
  int get hashCode => Object.hash(by, op);

  @override
  String toString() => toJson().toString();
}

class PraseV2Result extends TableResult {
  PraseV2Result(this.inner);

  final PraseResult inner;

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

class PraseTable extends TableRules<PraseV2State, PraseV2Action, PraseV2Result> {
  final rules = PraseRules();

  @override
  String get id => 'prase';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  PraseConfig? _config;
  PraseConfig get config => _config ?? (throw StateError('prase: init first'));

  /// Banked total from which a write is a `nearWin` (config `nearWin`; absent in GTT configs = never).
  int? _nearWin;

  /// Extra rolls per turn of seats A and B ("Fér hra", spec "Config"); 0 without handicap.
  List<int> _extra = const [0, 0];

  @override
  PraseV2State init(Map<String, Object?> config, int seed) {
    _config = PraseConfig.fromJson(config);
    _nearWin = config['nearWin'] as int?;
    _extra = [config['extraRollsA'] as int? ?? 0, config['extraRollsB'] as int? ?? 0];
    return PraseV2State(rules.init(config, seed));
  }

  /// Starts from a config object (the UI reads tuning.yaml); [extraRolls] per seat A, B.
  PraseV2State start(PraseConfig c, int seed, {int? nearWin, List<int> extraRolls = const [0, 0]}) {
    _config = c;
    _nearWin = nearWin;
    _extra = List.unmodifiable(extraRolls);
    return PraseV2State(rules.start(c, seed));
  }

  /// Extra rolls per turn of [seat].
  int extraRolls(Seat seat) => _extra[seat.index];

  @override
  Seat? toMove(PraseV2State s) => s.over ? null : s.turn;

  @override
  List<PraseV2Action> legalActions(PraseV2State s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final a in rules.legalActions(s.inner)) PraseV2Action.fromInner(a)];

  @override
  PraseV2State apply(PraseV2State s, PraseV2Action action) {
    try {
      final next = rules.apply(s.inner, action.inner);
      final seat = s.turn;
      if (action.isRoll && next.bust && next.die == 1 && s.saved < extraRolls(seat)) {
        // An extra roll: the one costs only this roll, the turn and its gain stay (same rng call as the rules).
        return PraseV2State(s.inner.copyWith(die: 1, bust: false, rng: next.rng), saved: s.saved + 1);
      }
      return PraseV2State(next, saved: _seatOf(next.turn) == seat && !next.over ? s.saved : 0);
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// True when [next] came from a roll whose one an extra roll took back.
  bool savedOne(PraseV2State prev, PraseV2State next) => next.saved > prev.saved;

  /// The state as GTT's AI sees it when seat A plays: the AI only knows the `ai` side.
  PraseState _mirror(PraseState s) => s.copyWith(player: s.ai, ai: s.player, turn: s.turn == 'ai' ? 'player' : 'ai');

  @override
  PraseV2Action aiAction(PraseV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final view = seat == Seat.b ? s.inner : _mirror(s.inner);
    return PraseV2Action.fromInner(rules.aiAction(view, level, ai), as: seat);
  }

  @override
  PraseV2Result? result(PraseV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : PraseV2Result(r);
  }

  @override
  List<GameEvent> events(PraseV2State prev, PraseV2Action action, PraseV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    if (by != null && action.isRoll) {
      final busted = next.bust && next.die == 1;
      out.add(
        GameEvent(
          GameEventType.rolled,
          seat: by,
          pieces: [next.die],
          detail: savedOne(prev, next)
              ? 'saved'
              : busted
              ? 'low'
              : next.die == 6
              ? 'high'
              : '',
        ),
      );
      if (busted) out.add(GameEvent(GameEventType.missed, seat: by, pieces: [prev.turnScore]));
    } else if (by != null && action.isHold) {
      out.add(GameEvent(GameEventType.scored, seat: by, pieces: [prev.turnScore]));
      final near = _nearWin;
      if (!next.over && near != null && next.score(by) >= near && prev.score(by) < near) {
        out.add(GameEvent(GameEventType.nearWin, seat: by));
      }
    }
    if (next.over) {
      final r = result(next)!;
      out.add(r.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: r.winner));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Hold that wins: `score`; hold: `safe` (the gain is kept); roll on a gain: `risk`; first roll: `generic`.
  @override
  HintReason explain(PraseV2State s, PraseV2Action action) {
    if (action.isHold) return s.score(s.turn) + s.turnScore >= config.target ? HintReason.score : HintReason.safe;
    if (action.isRoll && s.turnScore > 0) return HintReason.risk;
    return HintReason.generic;
  }

  /// The state JSON; `saved` only when a seat has extra rolls, so v2 games read the same.
  Map<String, Object?> _json(PraseV2State s) => {...s.toJson(), if (_extra.any((e) => e > 0)) 'saved': s.saved};

  @override
  Map<String, Object?> view(PraseV2State s, Seat? seat) => _json(s)..remove('rng');

  @override
  PraseV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PraseV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'roll' => PraseV2Action.roll(seat),
      'hold' => PraseV2Action.hold(seat),
      final op => throw IllegalAction(id, {'by': seat.id, 'op': op}),
    };
  }

  @override
  Map<String, Object?> actionToJson(PraseV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PraseV2State s) => _json(s);
}
