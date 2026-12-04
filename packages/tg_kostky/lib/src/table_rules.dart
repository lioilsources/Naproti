import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/kostky.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2, plus the
/// extra rolls of "Fér hra" (config `extraRollsA`, `extraRollsB`) done here in the adapter.
/// GTT's `player` is seat A, `ai` is seat B. Pure Dart: no Flutter here.

/// Rolls per turn in the vendored rules.
const kostkyRolls = 3;

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class KostkyV2State {
  const KostkyV2State(this.inner, {this.extra = 0});

  final KostkyState inner;

  /// Extra rolls ("Fér hra") used in this turn on top of the [kostkyRolls] of the rules.
  final int extra;

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  List<int> get dice => inner.dice;

  /// Rolls made in this turn, extra rolls included.
  int get rolls => inner.rolls + extra;
  int get round => inner.round;
  List<int> table(Seat s) => inner.table(_sideOf(s));

  Map<String, Object?> toJson() => {
    'a': [...inner.player],
    'b': [...inner.ai],
    'turn': turn.id,
    'round': inner.round,
    'dice': [...inner.dice],
    'rolls': inner.rolls,
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by, op: roll, keep}`, `{by, op: score, cat}` or `{by: timeout}`.
class KostkyV2Action {
  const KostkyV2Action.roll(Seat this.by, this.keep) : op = 'roll', cat = -1;
  const KostkyV2Action.score(Seat this.by, this.cat) : op = 'score', keep = const [];
  const KostkyV2Action.timeout() : by = null, op = '', keep = const [], cat = -1;

  /// Null for timeout.
  final Seat? by;
  final String op;
  final List<int> keep;
  final int cat;

  bool get isRoll => op == 'roll';
  bool get isScore => op == 'score';

  KostkyAction get inner => switch (op) {
    'roll' => KostkyAction.roll(_sideOf(by!), keep),
    'score' => KostkyAction.score(_sideOf(by!), cat),
    _ => const KostkyAction.timeout(),
  };

  static KostkyV2Action fromInner(KostkyAction a, {Seat? as}) {
    if (a.by == 'timeout') return const KostkyV2Action.timeout();
    final seat = as ?? _seatOf(a.by);
    return a.op == 'roll' ? KostkyV2Action.roll(seat, a.keep) : KostkyV2Action.score(seat, a.cat);
  }

  Map<String, Object?> toJson() => switch (op) {
    'roll' => {'by': by!.id, 'op': 'roll', 'keep': keep},
    'score' => {'by': by!.id, 'op': 'score', 'cat': cat},
    _ => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is KostkyV2Action &&
      other.by == by &&
      other.op == op &&
      other.cat == cat &&
      other.keep.length == keep.length &&
      [for (var i = 0; i < keep.length; i++) other.keep[i] == keep[i]].every((x) => x);

  @override
  int get hashCode => Object.hash(by, op, cat, Object.hashAll(keep));

  @override
  String toString() => toJson().toString();
}

class KostkyV2Result extends TableResult {
  KostkyV2Result(this.inner);

  final KostkyResult inner;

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

class KostkyTable extends TableRules<KostkyV2State, KostkyV2Action, KostkyV2Result> {
  final rules = KostkyRules();

  @override
  String get id => 'kostky';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  KostkyConfig? _config;
  KostkyConfig get config => _config ?? (throw StateError('kostky: init first'));

  /// Extra rolls per turn of seats A and B ("Fér hra", spec "Config"); 0 without handicap.
  List<int> _extra = const [0, 0];

  @override
  KostkyV2State init(Map<String, Object?> config, int seed) {
    _config = KostkyConfig.fromJson(config);
    _extra = [config['extraRollsA'] as int? ?? 0, config['extraRollsB'] as int? ?? 0];
    return KostkyV2State(rules.init(config, seed));
  }

  /// Starts from a config object (the UI reads tuning.yaml); [extraRolls] per seat A, B.
  KostkyV2State start(KostkyConfig c, int seed, {List<int> extraRolls = const [0, 0]}) {
    _config = c;
    _extra = List.unmodifiable(extraRolls);
    return KostkyV2State(rules.start(c, seed));
  }

  /// Extra rolls per turn of [seat].
  int extraRolls(Seat seat) => _extra[seat.index];

  /// Most rolls [seat] may make in one turn.
  int maxRolls(Seat seat) => kostkyRolls + extraRolls(seat);

  /// True when the turn's rules rolls are used up and the seat may still take an extra roll.
  bool _extraLeft(KostkyV2State s) => s.inner.rolls == kostkyRolls && s.extra < extraRolls(s.turn);

  @override
  Seat? toMove(KostkyV2State s) => s.over ? null : s.turn;

  @override
  List<KostkyV2Action> legalActions(KostkyV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final inner = _extraLeft(s)
        ? rules.legalActions(s.inner.copyWith(rolls: kostkyRolls - 1))
        : rules.legalActions(s.inner);
    return [for (final a in inner) KostkyV2Action.fromInner(a)];
  }

  @override
  KostkyV2State apply(KostkyV2State s, KostkyV2Action action) {
    try {
      if (action.isRoll && action.by == s.turn && _extraLeft(s)) {
        // An extra roll: the rules roll as if it were the last one; the adapter counts it.
        return KostkyV2State(rules.apply(s.inner.copyWith(rolls: kostkyRolls - 1), action.inner), extra: s.extra + 1);
      }
      final next = rules.apply(s.inner, action.inner);
      return KostkyV2State(next, extra: action.isScore ? 0 : s.extra);
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// The state as GTT's AI sees it when [seat] plays: the AI only knows the `ai` side.
  KostkyState _mirror(KostkyState s) => s.copyWith(player: s.ai, ai: s.player, turn: s.turn == 'ai' ? 'player' : 'ai');

  @override
  KostkyV2Action aiAction(KostkyV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final inner = _extraLeft(s) ? s.inner.copyWith(rolls: kostkyRolls - 1) : s.inner;
    final view = seat == Seat.b ? inner : _mirror(inner);
    return KostkyV2Action.fromInner(rules.aiAction(view, level, ai), as: seat);
  }

  @override
  KostkyV2Result? result(KostkyV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : KostkyV2Result(r);
  }

  static bool _special(List<int> dice) {
    final n = diceCounts(dice);
    return n.contains(5) || catValue(kostkyLarge, dice) > 0;
  }

  @override
  List<GameEvent> events(KostkyV2State prev, KostkyV2Action action, KostkyV2State next) {
    final out = <GameEvent>[];
    if (action.isRoll) {
      out.add(
        GameEvent(
          GameEventType.rolled,
          seat: action.by,
          pieces: next.dice,
          cells: [
            for (var i = 0; i < 5; i++)
              if (prev.rolls == 0 || !action.keep.contains(i)) i,
          ],
          detail: _special(next.dice) ? 'special' : '',
        ),
      );
      return out;
    }
    if (action.isScore) {
      final points = next.table(action.by!)[action.cat];
      out.add(
        GameEvent(
          GameEventType.scored,
          seat: action.by,
          cells: [action.cat],
          pieces: [points],
          detail: points == 0 ? 'zero' : '',
        ),
      );
    }
    if (next.over) {
      final r = result(next)!;
      out.add(r.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: r.winner));
    } else if (action.isScore) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  @override
  HintReason explain(KostkyV2State s, KostkyV2Action action) =>
      action.isScore && catValue(action.cat, s.dice) > 0 ? HintReason.score : HintReason.generic;

  /// The state JSON; `extra` only when a seat has extra rolls, so v2 games read the same.
  Map<String, Object?> _json(KostkyV2State s) => {...s.toJson(), if (_extra.any((e) => e > 0)) 'extra': s.extra};

  @override
  Map<String, Object?> view(KostkyV2State s, Seat? seat) => _json(s)..remove('rng');

  @override
  KostkyV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KostkyV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'roll' => KostkyV2Action.roll(seat, List.unmodifiable((json['keep'] as List).cast<int>())),
      'score' => KostkyV2Action.score(seat, json['cat'] as int),
      final op => throw IllegalAction(id, {'by': seat.id, 'op': op}),
    };
  }

  @override
  Map<String, Object?> actionToJson(KostkyV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KostkyV2State s) => _json(s);
}
