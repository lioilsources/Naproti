import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'grid.dart';

/// Tečky a čtverečky, specs/games/tecky.md version 1. Pure Dart: no Flutter here (a test checks it).

class TeckyConfig {
  const TeckyConfig({
    this.size = 4,
    this.aiErrorPct = const [40, 20, 8, 0, 0],
    this.aiSearchEdges = const [0, 0, 0, 10, 20],
    this.aiNodes = 30000,
    this.star3Margin = 4,
  });

  factory TeckyConfig.fromJson(Map<String, Object?> j) => TeckyConfig(
    size: j['size'] as int? ?? 4,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 20, 8, 0, 0],
    aiSearchEdges: (j['aiSearchEdges'] as List?)?.cast<int>() ?? const [0, 0, 0, 10, 20],
    aiNodes: j['aiNodes'] as int? ?? 30000,
    star3Margin: j['star3Margin'] as int? ?? 4,
  );

  /// Boxes per side, 2–5.
  final int size;
  final List<int> aiErrorPct, aiSearchEdges;
  final int aiNodes, star3Margin;

  Map<String, Object?> toJson() => {
    'size': size,
    'aiErrorPct': aiErrorPct,
    'aiSearchEdges': aiSearchEdges,
    'aiNodes': aiNodes,
    'star3Margin': star3Margin,
  };
}

class TeckyState {
  const TeckyState({
    required this.config,
    required this.lines,
    required this.boxes,
    required this.turn,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final TeckyConfig config;

  /// One char per edge: `.` free, `a`/`b` who drew it.
  final String lines;

  /// One char per box: `.` free, `a`/`b` whose it is.
  final String boxes;
  final Seat turn;
  final int plies;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int get size => config.size;
  TeckyGrid get grid => TeckyGrid(size);

  /// Drawn edges as a bit mask.
  int get mask {
    var m = 0;
    for (var e = 0; e < lines.length; e++) {
      if (lines.codeUnitAt(e) != 0x2E) m |= 1 << e;
    }
    return m;
  }

  int score(Seat s) => s.id.allMatches(boxes).length;
}

/// `{by, edge}` or `{by: timeout}`.
class TeckyAction {
  const TeckyAction(Seat this.by, this.edge);
  const TeckyAction.timeout() : by = null, edge = -1;

  final Seat? by;
  final int edge;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'edge': edge};

  @override
  bool operator ==(Object other) => other is TeckyAction && other.by == by && other.edge == edge;

  @override
  int get hashCode => Object.hash(by, edge);

  @override
  String toString() => toJson().toString();
}

class TeckyResult extends TableResult {
  TeckyResult(this.scoreA, this.scoreB, this.size, this.star3Margin);

  @override
  final int scoreA, scoreB;
  final int size, star3Margin;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars => switch (winner) {
    Seat.a => scoreA - scoreB >= star3Margin ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'size': size};
}

class TeckyRules extends TableRules<TeckyState, TeckyAction, TeckyResult> {
  @override
  String get id => 'tecky';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  TeckyState init(Map<String, Object?> config, int seed) {
    final c = TeckyConfig.fromJson(config);
    if (c.size < 2 || c.size > 5) throw ArgumentError.value(c.size, 'size', 'tecky: 2–5 boxes per side');
    final g = TeckyGrid(c.size);
    return TeckyState(
      config: c,
      lines: '.' * g.edgeCount,
      boxes: '.' * g.boxCount,
      turn: Seat.a,
      plies: 0,
      over: false,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(TeckyState s) => s.over ? null : s.turn;

  @override
  List<TeckyAction> legalActions(TeckyState s, Seat seat) => s.over || seat != s.turn
      ? const []
      : [
          for (var e = 0; e < s.lines.length; e++)
            if (s.lines[e] == '.') TeckyAction(seat, e),
        ];

  /// Boxes that drawing [edge] closes on [lines], ascending.
  static List<int> closedBy(TeckyGrid g, String lines, int edge) => [
    for (final b in g.edgeBoxes[edge])
      if (g.boxEdges[b].every((e) => e == edge || lines[e] != '.')) b,
  ];

  @override
  TeckyState apply(TeckyState s, TeckyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _end(s);
    if (a.by != s.turn || a.edge < 0 || a.edge >= s.lines.length || s.lines[a.edge] != '.') {
      throw IllegalAction(id, a.toJson());
    }
    final closed = closedBy(s.grid, s.lines, a.edge);
    final lines = s.lines.replaceRange(a.edge, a.edge + 1, a.by!.id);
    final boxes = s.boxes.split('');
    for (final b in closed) {
      boxes[b] = a.by!.id;
    }
    final next = TeckyState(
      config: s.config,
      lines: lines,
      boxes: boxes.join(),
      turn: closed.isEmpty ? s.turn.other : s.turn,
      plies: s.plies + 1,
      over: false,
      winner: null,
      rng: s.rng,
    );
    return lines.contains('.') ? next : _end(next);
  }

  TeckyState _end(TeckyState s) {
    final a = s.score(Seat.a), b = s.score(Seat.b);
    return TeckyState(
      config: s.config,
      lines: s.lines,
      boxes: s.boxes,
      turn: s.turn,
      plies: s.plies,
      over: true,
      winner: a == b ? null : (a > b ? Seat.a : Seat.b),
      rng: s.rng,
    );
  }

  @override
  TeckyResult? result(TeckyState s) =>
      s.over ? TeckyResult(s.score(Seat.a), s.score(Seat.b), s.size, s.config.star3Margin) : null;

  @override
  TeckyAction aiAction(TeckyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = legalActions(s, seat);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return legal[ai.nextInt(legal.length)];
    final an = TeckyAnalysis(s.grid);
    final mask = s.mask;
    if (legal.length <= s.config.aiSearchEdges[level - 1]) {
      final e = TeckySearch(an, s.config.aiNodes).best(mask);
      if (e >= 0) return TeckyAction(seat, e);
    }
    final caps = an.captures(mask);
    if (caps.isNotEmpty) {
      final free = an.freeCapture(mask);
      if (free >= 0) return TeckyAction(seat, free);
      final f = level >= 4 ? an.doubleDeal(mask) : -1;
      return TeckyAction(seat, f >= 0 ? f : caps.first);
    }
    if (level >= 2) {
      final safe = an.safeEdges(mask);
      if (safe.isNotEmpty) return TeckyAction(seat, safe[ai.nextInt(safe.length)]);
    }
    if (level <= 2) return legal[ai.nextInt(legal.length)];
    var best = legal.first.edge;
    var bestV = an.giveaway(mask, best);
    for (final a in legal.skip(1)) {
      final v = an.giveaway(mask, a.edge);
      if (v < bestV) {
        bestV = v;
        best = a.edge;
      }
    }
    return TeckyAction(seat, best);
  }

  @override
  List<GameEvent> events(TeckyState prev, TeckyAction a, TeckyState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, cells: [a.edge]),
    ];
    for (var b = 0; b < next.boxes.length; b++) {
      if (prev.boxes[b] == '.' && next.boxes[b] != '.') {
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [b], cells: [b]));
      }
    }
    final half = next.boxes.length;
    if (2 * prev.score(seat) <= half && 2 * next.score(seat) > half) {
      out.add(GameEvent(GameEventType.nearWin, seat: seat));
    }
    if (next.over) {
      out.add(_endEvent(next));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  GameEvent _endEvent(TeckyState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(TeckyState s, TeckyAction action) {
    if (action.by == null) return HintReason.generic;
    final an = TeckyAnalysis(s.grid);
    final mask = s.mask;
    if (an.closes(mask, action.edge) > 0) return HintReason.score;
    return an.isSafe(mask, action.edge) ? HintReason.safe : HintReason.generic;
  }

  @override
  Map<String, Object?> view(TeckyState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  TeckyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const TeckyAction.timeout();
    return TeckyAction(Seat.fromId(json['by'] as String), json['edge'] as int);
  }

  @override
  Map<String, Object?> actionToJson(TeckyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(TeckyState s) => {
    'size': s.size,
    'lines': s.lines,
    'boxes': s.boxes,
    'turn': s.turn.id,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
