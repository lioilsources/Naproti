import 'package:table_api/table_api.dart';

/// Člověče, nezlob se, specs/games/clovece.md version 1: board geometry, config, state, actions, result.
/// Pure Dart: no Flutter here (a test checks it).

const cloveceSide = 11;
const trackLen = 40;
const goalLen = 4;

/// The deepest goal square; progress runs −1 (home) … 39 (track) … 40–43 (goal).
const lastProgress = trackLen + goalLen - 1;

const _seatOffset = {Seat.a: 0, Seat.b: 20};

/// The 40 track cells as (row, column) in seat A coordinates, from A's start (10,4) clockwise.
const _track = [
  (10, 4), (9, 4), (8, 4), (7, 4), (6, 4), (6, 3), (6, 2), (6, 1), (6, 0), (5, 0), //
  (4, 0), (4, 1), (4, 2), (4, 3), (4, 4), (3, 4), (2, 4), (1, 4), (0, 4), (0, 5), //
  (0, 6), (1, 6), (2, 6), (3, 6), (4, 6), (4, 7), (4, 8), (4, 9), (4, 10), (5, 10), //
  (6, 10), (6, 9), (6, 8), (6, 7), (6, 6), (7, 6), (8, 6), (9, 6), (10, 6), (10, 5),
];
const _goalA = [(9, 5), (8, 5), (7, 5), (6, 5)];
const _homeA = [(8, 1), (8, 2), (9, 1), (9, 2)];

int _cell((int, int) rc) => rc.$1 * cloveceSide + rc.$2;
int _turn(int cell) => cloveceSide * cloveceSide - 1 - cell;

/// Grid cell of track square [abs] (absolute, 0 = A's start).
int trackCell(int abs) => _cell(_track[abs % trackLen]);

/// Absolute track square of [progress] (0–39) of [seat].
int absOf(Seat seat, int progress) => (progress + _seatOffset[seat]!) % trackLen;

/// Grid cell (seat A coordinates) of figure [i] of [seat] at [progress].
int cellOf(Seat seat, int i, int progress) {
  if (progress >= 0 && progress < trackLen) return trackCell(absOf(seat, progress));
  final a = progress < 0 ? _cell(_homeA[i]) : _cell(_goalA[progress - trackLen]);
  return seat == Seat.a ? a : _turn(a);
}

/// The 40 track cells in order from A's start, for drawing.
List<int> get trackCells => [for (var i = 0; i < trackLen; i++) trackCell(i)];

/// Piece id in events: A `i`, B `4 + i`.
int pieceId(Seat seat, int i) => seat == Seat.a ? i : goalLen + i;

class CloveceConfig {
  const CloveceConfig({
    this.figures = 4,
    this.maxSixes = 3,
    this.tries = 3,
    this.aiErrorPct = const [50, 30, 15, 5, 0],
    this.aiSafetyFrom = 3,
    this.start,
  });

  factory CloveceConfig.fromJson(Map<String, Object?> j) {
    final start = j['start'] as Map?;
    return CloveceConfig(
      figures: j['figures'] as int? ?? 4,
      maxSixes: j['maxSixes'] as int? ?? 3,
      tries: j['tries'] as int? ?? 3,
      aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [50, 30, 15, 5, 0],
      aiSafetyFrom: j['aiSafetyFrom'] as int? ?? 3,
      start: start == null
          ? null
          : {Seat.a: (start['a'] as List).cast<int>(), Seat.b: (start['b'] as List).cast<int>()},
    );
  }

  final int figures, maxSixes, tries, aiSafetyFrom;
  final List<int> aiErrorPct;

  /// Test and tutorial start positions per seat (progress values).
  final Map<Seat, List<int>>? start;
}

class CloveceState {
  const CloveceState({
    required this.config,
    required this.a,
    required this.b,
    required this.turn,
    required this.moving,
    required this.roll,
    required this.sixes,
    required this.tries,
    required this.plies,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final CloveceConfig config;

  /// Progress of each figure: −1 home, 0–39 track (from the own start), 40–43 goal.
  final List<int> a, b;
  final Seat turn;

  /// Phase `move` (true): the mover picks a figure for [roll]; else phase `roll`.
  final bool moving;
  final int roll, sixes, tries, plies;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  List<int> of(Seat s) => s == Seat.a ? a : b;
  int home(Seat s) => of(s).where((p) => p >= trackLen).length;

  CloveceState copy({
    List<int>? a,
    List<int>? b,
    Seat? turn,
    bool? moving,
    int? roll,
    int? sixes,
    int? tries,
    bool? over,
    Seat? winner,
    int? rng,
  }) => CloveceState(
    config: config,
    a: a ?? this.a,
    b: b ?? this.b,
    turn: turn ?? this.turn,
    moving: moving ?? this.moving,
    roll: roll ?? this.roll,
    sixes: sixes ?? this.sixes,
    tries: tries ?? this.tries,
    plies: plies + 1,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

enum CloveceOp { roll, move, timeout }

class CloveceAction {
  const CloveceAction.roll(Seat this.by) : op = CloveceOp.roll, piece = -1;
  const CloveceAction.move(Seat this.by, this.piece) : op = CloveceOp.move;
  const CloveceAction.timeout() : by = null, op = CloveceOp.timeout, piece = -1;

  final Seat? by;
  final CloveceOp op;
  final int piece;

  Map<String, Object?> toJson() => switch (op) {
    CloveceOp.roll => {'by': by!.id, 'op': 'roll'},
    CloveceOp.move => {'by': by!.id, 'op': 'move', 'piece': piece},
    CloveceOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) => other is CloveceAction && other.by == by && other.op == op && other.piece == piece;

  @override
  int get hashCode => Object.hash(by, op, piece);

  @override
  String toString() => toJson().toString();
}

class CloveceResult extends TableResult {
  CloveceResult(this.winner, this.scoreA, this.scoreB, this.plies);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int plies;

  @override
  int get stars => switch (winner) {
    Seat.a => scoreB == 0 ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}
