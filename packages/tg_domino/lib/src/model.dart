import 'package:table_api/table_api.dart';

/// Domino state, actions and result (specs/games/domino.md version 1). Pure Dart: no Flutter here.

const dominoTop = 6;
const dominoTiles = 28;

/// Tile [id] as `(lo, hi)`: for hi 0..6, lo 0..hi in turn.
(int, int) dominoTile(int id) {
  var hi = 0;
  while ((hi + 1) * (hi + 2) ~/ 2 <= id) {
    hi++;
  }
  return (id - hi * (hi + 1) ~/ 2, hi);
}

int dominoId(int a, int b) {
  final lo = a < b ? a : b, hi = a < b ? b : a;
  return hi * (hi + 1) ~/ 2 + lo;
}

int dominoPips(int id) {
  final (lo, hi) = dominoTile(id);
  return lo + hi;
}

class DominoConfig {
  const DominoConfig({this.hand = 7, this.target = 3, this.open = false, this.aiErrorPct = const [40, 20, 10, 5, 0]});

  factory DominoConfig.fromJson(Map<String, Object?> j) => DominoConfig(
    hand: j['hand'] as int? ?? 7,
    target: j['target'] as int? ?? 3,
    open: j['open'] as bool? ?? false,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 20, 10, 5, 0],
  );

  final int hand, target;
  final bool open;
  final List<int> aiErrorPct;
}

/// The end of a finished round, public (spec "Stav").
class DominoRoundEnd {
  const DominoRoundEnd({
    required this.line,
    required this.origin,
    required this.hands,
    this.winner,
    this.blocked = false,
  });

  final List<(int, int)> line;
  final int origin;
  final Map<Seat, List<int>> hands;
  final Seat? winner;
  final bool blocked;

  Map<String, Object?> toJson() => {
    'line': [
      for (final (l, r) in line) [l, r],
    ],
    'origin': origin,
    'hands': {for (final s in Seat.values) s.id: hands[s]},
    'winner': winner?.id ?? 'draw',
    'end': blocked ? 'blocked' : 'out',
  };
}

class DominoState {
  const DominoState({
    required this.config,
    required this.hands,
    required this.boneyard,
    required this.line,
    required this.origin,
    required this.turn,
    required this.round,
    required this.wins,
    required this.lacks,
    required this.plays,
    required this.lastRound,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final DominoConfig config;
  final Map<Seat, List<int>> hands;
  final List<int> boneyard;

  /// Oriented tiles left to right; neighbouring halves match.
  final List<(int, int)> line;
  final int origin;
  final Seat turn;
  final int round;
  final Map<Seat, int> wins;

  /// Bit v set: the seat has shown it holds no tile with v.
  final Map<Seat, int> lacks;
  final int plays;
  final DominoRoundEnd? lastRound;
  final bool over;
  final Seat? winner;
  final int rng;

  int? get leftEnd => line.isEmpty ? null : line.first.$1;
  int? get rightEnd => line.isEmpty ? null : line.last.$2;

  DominoState copy({
    Map<Seat, List<int>>? hands,
    List<int>? boneyard,
    List<(int, int)>? line,
    int? origin,
    Seat? turn,
    int? round,
    Map<Seat, int>? wins,
    Map<Seat, int>? lacks,
    int? plays,
    DominoRoundEnd? lastRound,
    bool? over,
    Seat? winner,
    int? rng,
  }) => DominoState(
    config: config,
    hands: hands ?? this.hands,
    boneyard: boneyard ?? this.boneyard,
    line: line ?? this.line,
    origin: origin ?? this.origin,
    turn: turn ?? this.turn,
    round: round ?? this.round,
    wins: wins ?? this.wins,
    lacks: lacks ?? this.lacks,
    plays: plays ?? this.plays,
    lastRound: lastRound ?? this.lastRound,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

enum DominoOp { play, draw, pass }

/// `{by, op: play, tile, end}`, `{by, op: draw|pass}` or `{by: timeout}`.
class DominoAction {
  const DominoAction.play(Seat this.by, this.tile, this.right) : op = DominoOp.play;
  const DominoAction.draw(Seat this.by) : op = DominoOp.draw, tile = -1, right = false;
  const DominoAction.pass(Seat this.by) : op = DominoOp.pass, tile = -1, right = false;
  const DominoAction.timeout() : by = null, op = DominoOp.pass, tile = -1, right = false;

  final Seat? by;
  final DominoOp op;
  final int tile;

  /// The end of a play: true `r`, false `l`.
  final bool right;

  Map<String, Object?> toJson() => by == null
      ? {'by': 'timeout'}
      : {
          'by': by!.id,
          'op': op.name,
          if (op == DominoOp.play) ...{'tile': tile, 'end': right ? 'r' : 'l'},
        };

  @override
  bool operator ==(Object other) =>
      other is DominoAction && other.by == by && other.op == op && other.tile == tile && other.right == right;

  @override
  int get hashCode => Object.hash(by, op, tile, right);

  @override
  String toString() => toJson().toString();
}

class DominoResult extends TableResult {
  DominoResult(this.winner, this.wins);

  @override
  final Seat? winner;
  final Map<Seat, int> wins;

  @override
  int get scoreA => wins[Seat.a]!;
  @override
  int get scoreB => wins[Seat.b]!;
  @override
  int get stars => switch (winner) {
    Seat.a => scoreB == 0 ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'rounds': scoreA + scoreB};
}
