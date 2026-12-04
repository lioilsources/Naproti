import 'package:table_api/table_api.dart';

/// Hadi a žebříky, specs/games/zebriky.md version 1. Pure Dart: no Flutter here (a test checks it).

/// The finish field; fields 1..49 are the path, 0 is a seat's nest.
const zebrikyFinish = 50;

/// Default layouts (spec "Config"): flat `from, to` pairs, ladders up, snakes down.
const zebrikyDefaultLayouts = [
  [4, 14, 9, 22, 20, 31, 28, 40, 18, 7, 35, 24, 43, 30, 47, 36],
  [2, 13, 11, 25, 23, 34, 32, 45, 16, 5, 29, 18, 39, 27, 48, 37],
  [6, 17, 14, 27, 24, 36, 37, 46, 21, 10, 33, 19, 42, 31, 49, 38],
];

class ZebrikyConfig {
  ZebrikyConfig({this.faces = 6, this.bounce = false, this.layouts = zebrikyDefaultLayouts}) {
    if (faces != 4 && faces != 6 && faces != 8) throw ArgumentError.value(faces, 'faces', 'd4, d6 or d8');
    if (layouts.isEmpty) throw ArgumentError.value(layouts, 'layouts', 'at least one layout');
    for (final l in layouts) {
      jumpsOf(l);
    }
  }

  factory ZebrikyConfig.fromJson(Map<String, Object?> j) => ZebrikyConfig(
    faces: j['faces'] as int? ?? 6,
    bounce: j['bounce'] as bool? ?? false,
    layouts: (j['layouts'] as List?)?.map((l) => (l as List).cast<int>()).toList() ?? zebrikyDefaultLayouts,
  );

  final int faces;
  final bool bounce;
  final List<List<int>> layouts;

  Map<String, Object?> toJson() => {'faces': faces, 'bounce': bounce, 'layouts': layouts};

  /// The jumps of a flat `from, to` list as a map; throws on an invalid layout (spec "Config").
  static Map<int, int> jumpsOf(List<int> flat) {
    if (flat.length.isOdd) throw ArgumentError.value(flat, 'layout', 'pairs');
    final out = <int, int>{};
    for (var i = 0; i < flat.length; i += 2) {
      final (f, t) = (flat[i], flat[i + 1]);
      if (f < 1 || f >= zebrikyFinish || t < 1 || t >= zebrikyFinish || f == t || out.containsKey(f)) {
        throw ArgumentError.value(flat, 'layout', 'bad jump $f → $t');
      }
      out[f] = t;
    }
    if (out.values.any(out.containsKey)) throw ArgumentError.value(flat, 'layout', 'a jump ends on a jump');
    return out;
  }
}

class ZebrikyState {
  const ZebrikyState({
    required this.config,
    required this.pos,
    required this.turn,
    required this.plies,
    required this.last,
    required this.layout,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final ZebrikyConfig config;

  /// Fields of seat A's and seat B's figure (0 = nest, 50 = finish).
  final List<int> pos;
  final Seat turn;
  final int plies;

  /// The last face rolled; 0 before the first roll.
  final int last;
  final int layout;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int posOf(Seat s) => pos[s.index];

  /// Jumps of this game's layout: start field → end field.
  Map<int, int> get jumps => ZebrikyConfig.jumpsOf(config.layouts[layout]);

  ZebrikyState copyWith({List<int>? pos, Seat? turn, int? plies, int? last, bool? over, Seat? winner, int? rng}) =>
      ZebrikyState(
        config: config,
        pos: pos ?? this.pos,
        turn: turn ?? this.turn,
        plies: plies ?? this.plies,
        last: last ?? this.last,
        layout: layout,
        over: over ?? this.over,
        winner: winner ?? this.winner,
        rng: rng ?? this.rng,
      );
}

/// `{by, op: roll}` or `{by: timeout}`.
class ZebrikyAction {
  const ZebrikyAction.roll(Seat this.by);
  const ZebrikyAction.timeout() : by = null;

  final Seat? by;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': 'roll'};

  @override
  bool operator ==(Object other) => other is ZebrikyAction && other.by == by;

  @override
  int get hashCode => by.hashCode;

  @override
  String toString() => toJson().toString();
}

/// One roll walked through: the face, the start, where the walk stopped (after a bounce) and the jump end.
typedef ZebrikyMove = ({int face, int from, int landed, int end, bool bounced});

class ZebrikyResult extends TableResult {
  ZebrikyResult(this.winner, this.pos, this.plies);

  @override
  final Seat? winner;
  final List<int> pos;
  final int plies;

  @override
  int get scoreA => pos[0];
  @override
  int get scoreB => pos[1];
  @override
  int get stars => switch (winner) {
    Seat.a => 3,
    null => 2,
    Seat.b => 1,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}

class ZebrikyRules extends TableRules<ZebrikyState, ZebrikyAction, ZebrikyResult> {
  @override
  String get id => 'zebriky';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  ZebrikyState init(Map<String, Object?> config, int seed) {
    final c = ZebrikyConfig.fromJson(config);
    final r = Prng(seed);
    // Small seeds give small first numbers: two draws are thrown away so the layout varies (spec "Průběh").
    r
      ..nextU32()
      ..nextU32();
    final layout = r.nextInt(c.layouts.length);
    return ZebrikyState(
      config: c,
      pos: const [0, 0],
      turn: Seat.a,
      plies: 0,
      last: 0,
      layout: layout,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(ZebrikyState s) => s.over ? null : s.turn;

  @override
  List<ZebrikyAction> legalActions(ZebrikyState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [ZebrikyAction.roll(seat)];

  /// The walk of [face] from [from] (spec "Průběh" 2–3).
  static ZebrikyMove walk(ZebrikyState s, int from, int face) {
    var landed = from + face;
    var bounced = false;
    if (landed > zebrikyFinish) {
      bounced = s.config.bounce;
      landed = bounced ? 2 * zebrikyFinish - landed : zebrikyFinish;
    }
    return (face: face, from: from, landed: landed, end: s.jumps[landed] ?? landed, bounced: bounced);
  }

  /// The move [next] made from [prev] (the roll is in `next.last`); null for a timeout.
  static ZebrikyMove? moveOf(ZebrikyState prev, ZebrikyState next) =>
      next.plies == prev.plies ? null : walk(prev, prev.posOf(prev.turn), next.last);

  @override
  ZebrikyState apply(ZebrikyState s, ZebrikyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) {
      final (pa, pb) = (s.pos[0], s.pos[1]);
      return s.copyWith(over: true, winner: pa == pb ? null : (pa > pb ? Seat.a : Seat.b));
    }
    if (a.by != s.turn) throw IllegalAction(id, a.toJson());
    final r = Prng(s.rng);
    final face = 1 + r.nextInt(s.config.faces);
    final m = walk(s, s.posOf(s.turn), face);
    final pos = [...s.pos]..[s.turn.index] = m.end;
    final won = m.end == zebrikyFinish;
    return s.copyWith(
      pos: pos,
      turn: won ? s.turn : s.turn.other,
      plies: s.plies + 1,
      last: face,
      over: won,
      winner: won ? s.turn : null,
      rng: r.state,
    );
  }

  @override
  ZebrikyResult? result(ZebrikyState s) => s.over ? ZebrikyResult(s.winner, s.pos, s.plies) : null;

  /// The roll is the only action; level and the AI stream are not used (spec "AI").
  @override
  ZebrikyAction aiAction(ZebrikyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return ZebrikyAction.roll(seat);
  }

  static bool _near(int pos, int faces) => zebrikyFinish - pos >= 1 && zebrikyFinish - pos <= faces;

  @override
  List<GameEvent> events(ZebrikyState prev, ZebrikyAction a, ZebrikyState next) {
    final m = moveOf(prev, next);
    if (a.by == null || m == null) return [_endEvent(next)];
    final seat = a.by!;
    final faces = prev.config.faces;
    final piece = [seat.index];
    final out = <GameEvent>[
      GameEvent(GameEventType.rolled, seat: seat, detail: m.face == faces ? 'high' : (m.face == 1 ? 'low' : '')),
      GameEvent(
        GameEventType.moved,
        seat: seat,
        pieces: piece,
        cells: [m.from, m.landed],
        detail: m.bounced ? 'bounce' : '',
      ),
      if (m.end > m.landed)
        GameEvent(GameEventType.promoted, seat: seat, pieces: piece, cells: [m.landed, m.end], detail: 'ladder'),
      if (m.end < m.landed)
        GameEvent(GameEventType.missed, seat: seat, pieces: piece, cells: [m.landed, m.end], detail: 'snake'),
    ];
    if (!next.over && _near(m.end, faces) && !_near(m.from, faces)) {
      out.add(GameEvent(GameEventType.nearWin, seat: seat, pieces: piece));
    }
    out.add(next.over ? _endEvent(next) : GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(ZebrikyState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  Map<String, Object?> view(ZebrikyState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..['faces'] = s.config.faces
    ..['jumps'] = s.config.layouts[s.layout];

  @override
  ZebrikyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const ZebrikyAction.timeout();
    if (json['op'] != 'roll') throw IllegalAction(id, json);
    return ZebrikyAction.roll(Seat.fromId(json['by'] as String));
  }

  @override
  Map<String, Object?> actionToJson(ZebrikyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(ZebrikyState s) => {
    'pos': s.pos,
    'turn': s.turn.id,
    'plies': s.plies,
    'last': s.last,
    'layout': s.layout,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
