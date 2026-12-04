import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_kulicky/tg_kulicky.dart' show DuelResult;

import 'rules.dart';

/// specs/games/cara.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Each seat has its own scatter in the config (handicap-ready),
/// so the inner rules always get level 1 of a one-entry table. Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class CaraV2Config {
  const CaraV2Config({
    required this.rounds,
    required this.linePoints,
    required this.roundPoints,
    required this.scatterA,
    required this.scatterB,
    required this.aiAim,
    required this.aimMin,
    required this.aimMax,
    required this.starMargins,
    this.lineTolA = 0,
    this.lineTolB = 0,
  });

  factory CaraV2Config.fromJson(Map<String, Object?> j) {
    List<int> ints(String k) => List.unmodifiable((j[k] as List).cast<int>());
    return CaraV2Config(
      rounds: j['rounds'] as int,
      linePoints: j['linePoints'] as int,
      roundPoints: j['roundPoints'] as int,
      scatterA: j['scatterA'] as int,
      scatterB: j['scatterB'] as int,
      aiAim: ints('aiAim'),
      aimMin: j['aimMin'] as int,
      aimMax: j['aimMax'] as int,
      starMargins: ints('starMargins'),
      lineTolA: j['lineTolA'] as int? ?? 0,
      lineTolB: j['lineTolB'] as int? ?? 0,
    );
  }

  /// From tuning.yaml `games.cara` with the scatter and the line tolerance (mm) of each seat.
  factory CaraV2Config.fromTuning(
    TuningGamesCara t, {
    required int scatterA,
    required int scatterB,
    int lineTolA = 0,
    int lineTolB = 0,
  }) => CaraV2Config(
    rounds: t.rounds,
    linePoints: t.linePoints,
    roundPoints: t.roundPoints,
    scatterA: scatterA,
    scatterB: scatterB,
    aiAim: List.unmodifiable(t.aiAim),
    aimMin: t.aimMin,
    aimMax: t.aimMax,
    starMargins: List.unmodifiable(t.starMargins),
    lineTolA: lineTolA,
    lineTolB: lineTolB,
  );

  final int rounds, linePoints, roundPoints, scatterA, scatterB, aimMin, aimMax;
  final List<int> aiAim, starMargins;

  /// Version 3 ("Fér hra", 8.4): a coin of the seat landing at most this many mm from the line counts as on it.
  final int lineTolA, lineTolB;

  int scatterOf(Seat s) => s == Seat.a ? scatterA : scatterB;
  int lineTolOf(Seat s) => s == Seat.a ? lineTolA : lineTolB;

  /// The GTT config: `scatter` is seat A's, `aiScatter` seat B's, both used at level 1.
  CaraConfig get inner => CaraConfig(
    rounds: rounds,
    linePoints: linePoints,
    roundPoints: roundPoints,
    scatter: [scatterA],
    aiScatter: [scatterB],
    aiAim: aiAim,
    starMargins: starMargins,
  );

  Map<String, Object?> toJson() => {
    'rounds': rounds,
    'linePoints': linePoints,
    'roundPoints': roundPoints,
    'scatterA': scatterA,
    'scatterB': scatterB,
    'aiAim': aiAim,
    'aimMin': aimMin,
    'aimMax': aimMax,
    'starMargins': starMargins,
    if (lineTolA != 0) 'lineTolA': lineTolA,
    if (lineTolB != 0) 'lineTolB': lineTolB,
  };
}

class CaraV2State {
  const CaraV2State(this.inner);

  final CaraState inner;

  int get round => inner.round;
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int pointsOf(Seat s) => s == Seat.a ? inner.playerPts : inner.aiPts;
  CaraCoin coinOf(Seat s) => s == Seat.a ? inner.playerCoin : inner.aiCoin;

  /// True once [s] has a coin of the current or the last round lying on the table.
  bool thrown(Seat s) => s == Seat.a ? (turn == Seat.b || round > 1) : (turn == Seat.a && round > 1);

  Map<String, Object?> toJson() => {
    'round': inner.round,
    'turn': turn.id,
    'a': inner.playerPts,
    'b': inner.aiPts,
    'coinA': inner.playerCoin.toJson(),
    'coinB': inner.aiCoin.toJson(),
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by: a|b, y}` (aim in mm from the line, negative short of it, seen from the thrower) or `{by: timeout}`.
class CaraV2Action {
  const CaraV2Action(Seat this.by, this.y);
  const CaraV2Action.timeout() : by = null, y = 0;

  /// Null for timeout.
  final Seat? by;
  final int y;

  bool get isThrow => by != null;

  CaraAction get inner => by == null ? const CaraAction.timeout() : CaraAction(y, 1, by: _sideOf(by!));

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'y': y};

  @override
  bool operator ==(Object other) => other is CaraV2Action && other.by == by && other.y == y;

  @override
  int get hashCode => Object.hash(by, y);

  @override
  String toString() => toJson().toString();
}

class CaraV2Result extends TableResult {
  CaraV2Result(this.inner);

  final DuelResult inner;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);
  @override
  int get scoreA => inner.playerPts;
  @override
  int get scoreB => inner.aiPts;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => baseJson();
}

class CaraTable extends TableRules<CaraV2State, CaraV2Action, CaraV2Result> {
  final rules = CaraRules();

  @override
  String get id => 'cara';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  CaraV2Config? _config;
  CaraV2Config get config => _config ?? (throw StateError('cara: init first'));

  @override
  CaraV2State init(Map<String, Object?> config, int seed) => start(CaraV2Config.fromJson(config), seed);

  CaraV2State start(CaraV2Config c, int seed) {
    _config = c;
    return CaraV2State(rules.start(c.inner, seed));
  }

  @override
  Seat? toMove(CaraV2State s) => s.over ? null : s.turn;

  /// Every whole-mm aim from `aimMin` to `aimMax` (the UI rounds the finger to the nearest one).
  @override
  List<CaraV2Action> legalActions(CaraV2State s, Seat seat) => s.over || seat != s.turn
      ? const []
      : [for (var y = config.aimMin; y <= config.aimMax; y++) CaraV2Action(seat, y)];

  @override
  CaraV2State apply(CaraV2State s, CaraV2Action action) {
    if (action.isThrow && (action.y < config.aimMin || action.y > config.aimMax)) {
      throw IllegalAction(id, action.toJson());
    }
    try {
      return CaraV2State(rules.apply(s.inner, _withTolerance(s, action).inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// The line tolerance of the thrower (8.4) without touching rules.dart: the landing is foreseen from the same
  /// stream and scatter as the rules use; within the tolerance the aim shifts by the landing, so the coin lands
  /// exactly on the line. Otherwise the action is passed on unchanged.
  CaraV2Action _withTolerance(CaraV2State s, CaraV2Action action) {
    final by = action.by;
    if (by == null || s.over || by != s.turn) return action;
    final tol = config.lineTolOf(by);
    if (tol <= 0) return action;
    final sc = config.scatterOf(by);
    final land = withRng(s.inner.rng, (p) => action.y + p.nextInt(2 * sc + 1) - sc).value;
    return land != 0 && land.abs() <= tol ? CaraV2Action(by, action.y - land) : action;
  }

  /// GTT's AI aims `aiAim[level − 1]` short of the line; it does not look at the state, so it serves both seats.
  @override
  CaraV2Action aiAction(CaraV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn || level < 1 || level > config.aiAim.length) {
      throw IllegalAction(id, {'by': seat.id, 'level': level});
    }
    final y = rules.aiAction(s.inner, level, ai).y;
    return CaraV2Action(seat, y.clamp(config.aimMin, config.aimMax));
  }

  @override
  CaraV2Result? result(CaraV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : CaraV2Result(r);
  }

  /// Who took the round point of the last finished round (both coins lie, no coin on the line); null otherwise.
  static Seat? closer(CaraV2State s) {
    if (s.turn != Seat.a || s.round < 2) return null;
    final a = s.coinOf(Seat.a), b = s.coinOf(Seat.b);
    if (a.y == 0 || b.y == 0) return null;
    if (!a.burnt && (b.burnt || a.y > b.y)) return Seat.a;
    if (!b.burnt && (a.burnt || b.y > a.y)) return Seat.b;
    return null;
  }

  /// Order: `moved` (pieces: landing y), `missed` when burnt; at the end of a round `scored` with detail `line`
  /// for each coin on the line, else `scored` for the closer coin; then `won`/`draw` or `turnPassed`.
  @override
  List<GameEvent> events(CaraV2State prev, CaraV2Action action, CaraV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    if (by != null) {
      final coin = next.coinOf(by);
      out.add(GameEvent(GameEventType.moved, seat: by, pieces: [coin.y], detail: coin.y == 0 ? 'line' : ''));
      if (coin.burnt) out.add(GameEvent(GameEventType.missed, seat: by, pieces: [coin.y]));
      if (next.round != prev.round) {
        for (final seat in Seat.values) {
          final gained = next.pointsOf(seat) - prev.pointsOf(seat);
          if (gained <= 0) continue;
          final line = next.coinOf(seat).y == 0;
          out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [gained], detail: line ? 'line' : ''));
        }
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (by != null) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// `safe` when the aim stays short of the line even with the seat's whole scatter, else `risk`.
  @override
  HintReason explain(CaraV2State s, CaraV2Action action) {
    final by = action.by;
    if (by == null) return HintReason.generic;
    return action.y + config.scatterOf(by) <= 0 ? HintReason.safe : HintReason.risk;
  }

  @override
  Map<String, Object?> view(CaraV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  CaraV2Action actionFromJson(Map<String, Object?> json) => json['by'] == 'timeout'
      ? const CaraV2Action.timeout()
      : CaraV2Action(Seat.fromId(json['by'] as String), json['y'] as int);

  @override
  Map<String, Object?> actionToJson(CaraV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(CaraV2State s) => s.toJson();
}
