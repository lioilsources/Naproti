import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/kulicky.md, version 2: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Each seat has its own scatter row (`scatterA`, `scatterB`), so two
/// people can share one row while the guide keeps GTT's `aiScatter`. Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

/// The v2 config: GTT's keys with `scatterA` / `scatterB` in place of `scatter` / `aiScatter` (both accepted).
KulickyConfig kulickyConfigFromJson(Map<String, Object?> j) => KulickyConfig.fromJson({
  ...j,
  'scatter': j['scatterA'] ?? j['scatter'],
  'aiScatter': j['scatterB'] ?? j['aiScatter'],
});

/// Hole radius of each seat's shots (version 3, "Fér hra" 8.4): `holeRA` / `holeRB`, default `holeR`.
({int a, int b}) kulickyHolesFromJson(Map<String, Object?> j) {
  final r = j['holeR'] as int;
  return (a: j['holeRA'] as int? ?? r, b: j['holeRB'] as int? ?? r);
}

/// The config the table plays with: [scatterA] / [scatterB] are the rows of the two seats.
KulickyConfig kulickyConfigOf(TuningGamesKulicky t, {required List<int> scatterA, required List<int> scatterB}) {
  final base = KulickyConfig.fromTuning(t);
  return KulickyConfig(
    rounds: base.rounds,
    holeR: base.holeR,
    holePoints: base.holePoints,
    closerPoints: base.closerPoints,
    scatter: List.unmodifiable(scatterA),
    aiScatter: List.unmodifiable(scatterB),
    starMargins: base.starMargins,
  );
}

class KulickyV2State {
  const KulickyV2State(this.inner);

  final KulickyState inner;

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get round => inner.round;
  int pts(Seat s) => s == Seat.a ? inner.playerPts : inner.aiPts;
  KulickyShot shot(Seat s) => s == Seat.a ? inner.playerShot : inner.aiShot;

  Map<String, Object?> _shot(KulickyShot s) => s.toJson();

  Map<String, Object?> toJson() => {
    'round': inner.round,
    'turn': turn.id,
    'pts': {'a': inner.playerPts, 'b': inner.aiPts},
    'shots': {'a': _shot(inner.playerShot), 'b': _shot(inner.aiShot)},
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by: a|b, x, y, level}` (aim point in mm, the hole at (0, 0), y towards B) or `{by: timeout}`.
class KulickyV2Action {
  const KulickyV2Action(Seat this.by, this.x, this.y, this.level);
  const KulickyV2Action.timeout() : by = null, x = 0, y = 0, level = 0;

  /// Null for timeout.
  final Seat? by;
  final int x, y, level;

  bool get isShot => by != null;

  KulickyAction get inner => by == null ? const KulickyAction.timeout() : KulickyAction(x, y, level, by: _sideOf(by!));

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'x': x, 'y': y, 'level': level};

  @override
  bool operator ==(Object other) =>
      other is KulickyV2Action && other.by == by && other.x == x && other.y == y && other.level == level;

  @override
  int get hashCode => Object.hash(by, x, y, level);

  @override
  String toString() => toJson().toString();
}

class KulickyV2Result extends TableResult {
  KulickyV2Result(this.inner);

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

class KulickyTable extends TableRules<KulickyV2State, KulickyV2Action, KulickyV2Result> {
  /// The vendored rules with seat A's hole; [_rulesB] has the same config with seat B's hole. Each shot is
  /// resolved by the shooter's rules, so a helped seat can have a bigger hole (8.4) without touching rules.dart.
  final rules = KulickyRules();
  final _rulesB = KulickyRules();
  int _holeA = 0, _holeB = 0;

  @override
  String get id => 'kulicky';
  @override
  int get specVersion => 3;

  /// TF: turns with physics; the shot is resolved inside [apply], the UI only plays the roll back.
  @override
  TurnModel get turnModel => TurnModel.turns;

  KulickyConfig get config => rules.config;

  @override
  KulickyV2State init(Map<String, Object?> config, int seed) {
    final holes = kulickyHolesFromJson(config);
    return start(kulickyConfigFromJson(config), seed, holeRA: holes.a, holeRB: holes.b);
  }

  /// [holeRA] / [holeRB]: the hole radius for each seat's shots (default `holeR` of [c]).
  KulickyV2State start(KulickyConfig c, int seed, {int? holeRA, int? holeRB}) {
    _holeA = holeRA ?? c.holeR;
    _holeB = holeRB ?? c.holeR;
    _rulesB.start(_withHole(c, _holeB), seed);
    return KulickyV2State(rules.start(_withHole(c, _holeA), seed));
  }

  static KulickyConfig _withHole(KulickyConfig c, int holeR) => KulickyConfig(
    rounds: c.rounds,
    holeR: holeR,
    holePoints: c.holePoints,
    closerPoints: c.closerPoints,
    scatter: c.scatter,
    aiScatter: c.aiScatter,
    starMargins: c.starMargins,
  );

  /// The hole radius (mm) that counts for [seat]'s shots.
  int holeROf(Seat seat) => seat == Seat.a ? _holeA : _holeB;

  @override
  Seat? toMove(KulickyV2State s) => s.over ? null : s.turn;

  List<int> _row(Seat seat) => seat == Seat.a ? config.scatter : config.aiScatter;

  /// Aims are continuous; this is a finite sample (straight at the hole and two hole widths beside it, for
  /// every level of the seat's row). [apply] takes any aim.
  @override
  List<KulickyV2Action> legalActions(KulickyV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final d = 2 * holeROf(seat);
    return [
      for (var level = 1; level <= _row(seat).length; level++)
        for (final (x, y) in [(0, 0), (-d, 0), (d, 0), (0, -d), (0, d)]) KulickyV2Action(seat, x, y, level),
    ];
  }

  @override
  KulickyV2State apply(KulickyV2State s, KulickyV2Action action) {
    try {
      return KulickyV2State((action.by == Seat.b ? _rulesB : rules).apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's AI for either seat: straight at the hole; the level picks the seat's scatter. No stream is used.
  @override
  KulickyV2Action aiAction(KulickyV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn || level < 1 || level > _row(seat).length) {
      throw IllegalAction(id, {'by': seat.id, 'level': level});
    }
    final a = rules.aiAction(s.inner, level, ai);
    return KulickyV2Action(seat, a.x, a.y, a.level);
  }

  @override
  KulickyV2Result? result(KulickyV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : KulickyV2Result(r);
  }

  /// A shot: `scored` (detail `hole`) or `missed`; after B's shot the round's `scored` (detail `closer`) for the
  /// nearer marble; then `turnPassed` to the next shooter, or `won` / `draw` at the end.
  @override
  List<GameEvent> events(KulickyV2State prev, KulickyV2Action action, KulickyV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    if (by != null) {
      final shot = next.shot(by);
      final cells = [shot.x, shot.y];
      out.add(
        shot.inHole
            ? GameEvent(GameEventType.scored, seat: by, cells: cells, detail: 'hole')
            : GameEvent(GameEventType.missed, seat: by, cells: cells),
      );
      if (by == Seat.b) {
        final a = next.shot(Seat.a), b = next.shot(Seat.b);
        if (!a.inHole && !b.inHole && a.d2 != b.d2) {
          final closer = a.d2 < b.d2 ? Seat.a : Seat.b;
          out.add(GameEvent(GameEventType.scored, seat: closer, pieces: [config.closerPoints], detail: 'closer'));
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

  /// Aiming at the hole is always the advice.
  @override
  HintReason explain(KulickyV2State s, KulickyV2Action action) =>
      action.x == 0 && action.y == 0 ? HintReason.score : HintReason.generic;

  @override
  Map<String, Object?> view(KulickyV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  KulickyV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KulickyV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    return KulickyV2Action(seat, json['x'] as int, json['y'] as int, json['level'] as int);
  }

  @override
  Map<String, Object?> actionToJson(KulickyV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KulickyV2State s) => s.toJson();
}
