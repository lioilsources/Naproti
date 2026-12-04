import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/kulecnik.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A (breaks from the bottom), `ai` is seat B. Junior removes balls before the break.
/// Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;
String _sideId(String side) => side == '' || side == 'draw' ? side : _seatOf(side).id;
String _otherGroup(String g) => g == 'solid' ? 'stripe' : (g == 'stripe' ? 'solid' : '');

class KulecnikV2Config {
  KulecnikV2Config(
    this.base, {
    required this.removed,
    required this.sampleAimR,
    required this.samplePowers,
    this.pocketPmA = 1000,
    this.pocketPmB = 1000,
  }) {
    final solids = removed.where((n) => groupOf(n) == 'solid').length;
    final stripes = removed.where((n) => groupOf(n) == 'stripe').length;
    if (solids != stripes || solids + stripes != removed.length || removed.contains(base.rack[0])) {
      throw ArgumentError('kulecnik: removed balls $removed must be as many solids as stripes, not the head ball');
    }
    groupSize = 7 - solids;
    if (pocketPmA < 1 || pocketPmB < 1) throw ArgumentError('kulecnik: pocketPmA/B must be positive');
    _shotA = _scaled(base, pocketPmA);
    _shotB = _scaled(base, pocketPmB);
  }

  factory KulecnikV2Config.fromJson(Map<String, Object?> j) => KulecnikV2Config(
    KulecnikConfig.fromJson(j),
    removed: List.unmodifiable(((j['removed'] as List?) ?? const []).cast<int>()),
    sampleAimR: j['sampleAimR'] as int,
    samplePowers: List.unmodifiable((j['samplePowers'] as List).cast<int>()),
    pocketPmA: j['pocketPmA'] as int? ?? 1000,
    pocketPmB: j['pocketPmB'] as int? ?? 1000,
  );

  final KulecnikConfig base;

  /// Balls off the table from the start (junior); as many solids as stripes.
  final List<int> removed;
  final int sampleAimR;
  final List<int> samplePowers;

  /// Balls of one group at the start (7, junior fewer).
  late final int groupSize;

  /// Pocket capture radius of each seat's shots in per mille of `pockets` (version 3, "Fér hra" 8.4); default 1000.
  final int pocketPmA, pocketPmB;

  late final KulecnikConfig _shotA, _shotB;

  /// The vendored config [seat]'s shots play with: [base] with that seat's pocket radii.
  KulecnikConfig shotConfig(Seat seat) => seat == Seat.a ? _shotA : _shotB;

  static KulecnikConfig _scaled(KulecnikConfig c, int pm) {
    if (pm == 1000) return c;
    return KulecnikConfig(
      tableW: c.tableW,
      tableH: c.tableH,
      ballR: c.ballR,
      pockets: List.unmodifiable([
        for (var i = 0; i < c.pockets.length; i++) i % 3 == 2 ? c.pockets[i] * pm ~/ 1000 : c.pockets[i],
      ]),
      rackDx: c.rackDx,
      rackDy: c.rackDy,
      rack: c.rack,
      maxSpeed: c.maxSpeed,
      dec: c.dec,
      eBall: c.eBall,
      eCushion: c.eCushion,
      maxSteps: c.maxSteps,
      aiCandidates: c.aiCandidates,
      aiScatter: c.aiScatter,
      aiPowerBase: c.aiPowerBase,
      aiPowerPerM: c.aiPowerPerM,
      starLeft: c.starLeft,
    );
  }
}

/// The vector config of `games.kulecnik`; [junior] takes `junior_removed` and `star_left_junior`; [pocketPmA] /
/// [pocketPmB] scale the pockets for each seat's shots (per mille, "Fér hra").
Map<String, Object?> kulecnikConfigJson(
  TuningGamesKulecnik t, {
  bool junior = false,
  int pocketPmA = 1000,
  int pocketPmB = 1000,
}) => {
  'tableW': t.tableW,
  'tableH': t.tableH,
  'ballR': t.ballR,
  'pockets': t.pockets,
  'rackDx': t.rackDx,
  'rackDy': t.rackDy,
  'rack': t.rack,
  'maxSpeed': t.maxSpeed,
  'dec': t.dec,
  'eBall': t.eBall,
  'eCushion': t.eCushion,
  'maxSteps': t.maxSteps,
  'aiCandidates': t.aiCandidates,
  'aiScatter': t.aiScatter,
  'aiPowerBase': t.aiPowerBase,
  'aiPowerPerM': t.aiPowerPerM,
  'starLeft': junior ? t.starLeftJunior : t.starLeft,
  'removed': junior ? t.juniorRemoved : const <int>[],
  'sampleAimR': t.sampleAimR,
  'samplePowers': t.samplePowers,
  'pocketPmA': pocketPmA,
  'pocketPmB': pocketPmB,
};

class KulecnikV2State {
  const KulecnikV2State(this.config, this.inner);

  final KulecnikV2Config config;
  final KulecnikState inner;

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get shots => inner.shots;
  List<Ball> get balls => inner.balls;

  /// '' (open table), 'solid' or 'stripe'.
  String groupOf(Seat s) => inner.groupOfSide(_sideOf(s));

  /// Balls of the seat's group on the table; open table = the whole group.
  int left(Seat s) => groupOf(s) == '' ? config.groupSize : inner.leftOf(groupOf(s));
  int potted(Seat s) => config.groupSize - left(s);

  Map<String, Object?> toJson() => {
    'balls': [for (final b in inner.balls) b.toJson()],
    'turn': turn.id,
    'groups': {'a': groupOf(Seat.a), 'b': groupOf(Seat.b)},
    'shots': inner.shots,
    'last': {..._lastJson(inner.last)},
    'winner': _sideId(inner.winner),
    'over': inner.over,
  };

  static Map<String, Object?> _lastJson(LastShot l) => {...l.toJson(), 'by': _sideId(l.by)};
}

/// `{by, op: shot, x, y, power}` (aim point in u, power 1–100) or `{by: timeout}`.
class KulecnikV2Action {
  const KulecnikV2Action.shot(Seat this.by, this.x, this.y, this.power);
  const KulecnikV2Action.timeout() : by = null, x = 0, y = 0, power = 0;

  /// Null for timeout.
  final Seat? by;
  final int x, y, power;

  bool get isShot => by != null;

  KulecnikAction get inner => isShot ? KulecnikAction.shot(_sideOf(by!), x, y, power) : const KulecnikAction.timeout();

  Map<String, Object?> toJson() =>
      isShot ? {'by': by!.id, 'op': 'shot', 'x': x, 'y': y, 'power': power} : {'by': 'timeout'};

  @override
  bool operator ==(Object other) =>
      other is KulecnikV2Action && other.by == by && other.x == x && other.y == y && other.power == power;

  @override
  int get hashCode => Object.hash(by, x, y, power);

  @override
  String toString() => toJson().toString();
}

class KulecnikV2Result extends TableResult {
  KulecnikV2Result(this.winner, this.scoreA, this.scoreB, this.stars, this.leftA, this.leftB);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB, stars;
  final int leftA, leftB;

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'left': {'a': leftA, 'b': leftB},
  };
}

class KulecnikTable extends TableRules<KulecnikV2State, KulecnikV2Action, KulecnikV2Result> {
  final rules = KulecnikRules();

  @override
  String get id => 'kulecnik';
  @override
  int get specVersion => 3;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  KulecnikV2State init(Map<String, Object?> config, int seed) => start(KulecnikV2Config.fromJson(config));

  KulecnikV2State start(KulecnikV2Config c) {
    final s = rules.start(c.base);
    final balls = [
      for (var i = 0; i < s.balls.length; i++)
        c.removed.contains(i) ? Ball(s.balls[i].x, s.balls[i].y, false) : s.balls[i],
    ];
    return KulecnikV2State(c, _with(s, balls: List.unmodifiable(balls)));
  }

  static KulecnikState _with(KulecnikState s, {List<Ball>? balls, String? playerGroup, String? turn}) => KulecnikState(
    balls: balls ?? s.balls,
    turn: turn ?? s.turn,
    playerGroup: playerGroup ?? s.playerGroup,
    shots: s.shots,
    last: s.last,
    winner: s.winner,
    over: s.over,
  );

  @override
  Seat? toMove(KulecnikV2State s) => s.over ? null : s.turn;

  /// Only a sample (contract "Akce", continuous): the eight compass directions at `sampleAimR` with each of
  /// `samplePowers`, then every ball on the table at the last power. [isLegal] decides legality.
  @override
  List<KulecnikV2Action> legalActions(KulecnikV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final c = s.config;
    final cue = s.balls[0];
    final r = c.sampleAimR;
    const dirs = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)];
    return [
      for (final p in c.samplePowers)
        for (final (dx, dy) in dirs) KulecnikV2Action.shot(seat, cue.x + dx * r, cue.y + dy * r, p),
      for (var i = 1; i < s.balls.length; i++)
        if (s.balls[i].on && (s.balls[i].x != cue.x || s.balls[i].y != cue.y))
          KulecnikV2Action.shot(seat, s.balls[i].x, s.balls[i].y, c.samplePowers.last),
    ];
  }

  @override
  bool isLegal(KulecnikV2State s, Seat seat, KulecnikV2Action action) {
    final cue = s.balls[0];
    return !s.over &&
        action.isShot &&
        action.by == seat &&
        seat == s.turn &&
        action.power >= 1 &&
        action.power <= 100 &&
        (action.x != cue.x || action.y != cue.y);
  }

  /// A shot plays with the shooter's pockets ([KulecnikV2Config.shotConfig]); the vendored `playShot` is the same
  /// one `rules.apply` calls, so without a handicap nothing changes.
  @override
  KulecnikV2State apply(KulecnikV2State s, KulecnikV2Action action) {
    if (action.isShot) {
      if (!isLegal(s, action.by!, action)) throw IllegalAction(id, action.toJson());
      final by = action.by!;
      return KulecnikV2State(
        s.config,
        playShot(s.config.shotConfig(by), s.inner, _sideOf(by), action.x, action.y, action.power),
      );
    }
    try {
      return KulecnikV2State(s.config, rules.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// The state as GTT's AI sees it when seat A shoots: the sides swap, so A's group becomes the `ai` group.
  KulecnikState _mirror(KulecnikState s) =>
      _with(s, playerGroup: _otherGroup(s.playerGroup), turn: s.turn == 'ai' ? 'player' : 'ai');

  @override
  KulecnikV2Action aiAction(KulecnikV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final a = rules.aiAction(seat == Seat.b ? s.inner : _mirror(s.inner), level, ai);
    return KulecnikV2Action.shot(seat, a.x, a.y, a.power);
  }

  @override
  KulecnikV2Result? result(KulecnikV2State s) {
    if (!s.over) return null;
    final winner = switch (s.inner.winner) {
      'player' => Seat.a,
      'ai' => Seat.b,
      _ => null,
    };
    final leftB = s.left(Seat.b);
    final sl = s.config.base.starLeft;
    final stars = winner != Seat.a ? 0 : (leftB >= sl[0] ? 3 : (leftB >= sl[1] ? 2 : 1));
    return KulecnikV2Result(winner, s.potted(Seat.a), s.potted(Seat.b), stars, s.left(Seat.a), leftB);
  }

  /// Balls of [seat]'s group in [pots] (the break counts every ball but the cue).
  static List<int> _own(KulecnikV2State prev, KulecnikV2State next, Seat seat) {
    final g = next.groupOf(seat);
    return [
      for (final n in next.inner.last.pots)
        if (n != 0 && (prev.shots == 0 || (g != '' && groupOf(n) == g))) n,
    ];
  }

  @override
  List<GameEvent> events(KulecnikV2State prev, KulecnikV2Action action, KulecnikV2State next) {
    final out = <GameEvent>[];
    if (action.isShot) {
      final by = action.by!;
      final last = next.inner.last;
      final own = _own(prev, next, by);
      final hit = last.firstHit < 0 ? const <int>[] : [last.firstHit];
      if (last.foul) {
        out.add(GameEvent(GameEventType.missed, seat: by, pieces: hit, cells: last.pots, detail: 'foul'));
      } else if (own.isNotEmpty) {
        out.add(GameEvent(GameEventType.scored, seat: by, pieces: own, cells: hit));
      } else {
        out.add(GameEvent(GameEventType.missed, seat: by, pieces: hit, cells: last.pots));
      }
      for (final seat in [by, by.other]) {
        final g = next.groupOf(seat);
        final before = g == '' ? 0 : prev.inner.leftOf(g);
        if (!next.over && g != '' && next.inner.leftOf(g) == 0 && (prev.groupOf(seat) == '' || before > 0)) {
          out.add(GameEvent(GameEventType.nearWin, seat: seat));
        }
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else if (action.isShot && next.turn != action.by) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Plays the shot on a copy: a win or own ball down = score, no foul = safe, else generic.
  @override
  HintReason explain(KulecnikV2State s, KulecnikV2Action action) {
    if (!isLegal(s, action.by ?? s.turn, action)) return HintReason.generic;
    final next = apply(s, action);
    if (next.over) return result(next)!.winner == action.by ? HintReason.score : HintReason.generic;
    if (next.inner.last.foul) return HintReason.generic;
    return _own(s, next, action.by!).isNotEmpty ? HintReason.score : HintReason.safe;
  }

  @override
  Map<String, Object?> view(KulecnikV2State s, Seat? seat) => s.toJson();

  @override
  KulecnikV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KulecnikV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    if (json['op'] != 'shot') throw IllegalAction(id, json);
    return KulecnikV2Action.shot(seat, json['x'] as int, json['y'] as int, json['power'] as int);
  }

  @override
  Map<String, Object?> actionToJson(KulecnikV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KulecnikV2State s) => s.toJson();
}
