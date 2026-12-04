import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/dama.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A (bottom, rows 7→0), `ai` is seat B. Pure Dart: no Flutter here.

/// Board characters in v2: `a`/`A` man/king of seat A, `b`/`B` of seat B, `.` empty.
String boardToV2(String gtt) => gtt.replaceAll('w', 'a').replaceAll('W', 'A');
String boardToGtt(String v2) => v2.replaceAll('a', 'w').replaceAll('A', 'W');

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class DamaV2State {
  const DamaV2State(this.inner, {this.fewerA = 0, this.fewerB = 0});

  final DamaState inner;

  /// Men left out of each seat's start (Fér hra, version 3); the score counts only men really taken.
  final int fewerA, fewerB;

  int fewer(Seat seat) => seat == Seat.a ? fewerA : fewerB;

  /// The next state of the same game.
  DamaV2State next(DamaState inner) => DamaV2State(inner, fewerA: fewerA, fewerB: fewerB);

  String get board => boardToV2(inner.board);
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get plies => inner.plies;

  /// Null while running or after a draw.
  Seat? get winner => inner.winner == 'player' || inner.winner == 'ai' ? _seatOf(inner.winner) : null;

  Map<String, Object?> toJson() => {
    'board': board,
    'turn': turn.id,
    'plies': inner.plies,
    'quiet': inner.quiet,
    'over': inner.over,
    'winner': switch (inner.winner) {
      'player' => 'a',
      'ai' => 'b',
      final w => w,
    },
    'byMaterial': inner.byMaterial,
    'rng': inner.rng,
    if (fewerA > 0 || fewerB > 0) 'fewer': {'a': fewerA, 'b': fewerB},
  };
}

/// `{by: a|b, path}` or `{by: timeout}`.
class DamaV2Action {
  const DamaV2Action(this.by, this.path);
  const DamaV2Action.timeout() : by = null, path = const [];

  /// Null for timeout.
  final Seat? by;
  final List<int> path;

  DamaAction get inner => by == null ? const DamaAction.timeout() : DamaAction(_sideOf(by!), path);

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'path': path};

  @override
  bool operator ==(Object other) => other is DamaV2Action && other.by == by && comparePaths(other.path, path) == 0;

  @override
  int get hashCode => Object.hash(by, Object.hashAll(path));

  @override
  String toString() => toJson().toString();
}

class DamaV2Result extends TableResult {
  DamaV2Result(this.inner, this.boardV2, {this.fewerA = 0, this.fewerB = 0});

  final DamaResult inner;
  final String boardV2;
  final int fewerA, fewerB;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// 100 per piece taken from the other seat (men left out by Fér hra do not count).
  @override
  int get scoreA => 100 * (12 - fewerB - _count(boardV2, 'b'));
  @override
  int get scoreB => 100 * (12 - fewerA - _count(boardV2, 'a'));
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'byMaterial': inner.byMaterial, 'plies': inner.plies};
}

int _count(String board, String team) {
  var n = 0;
  for (var i = 0; i < board.length; i++) {
    if (board[i].toLowerCase() == team) n++;
  }
  return n;
}

/// Pieces of a seat at or below which the other seat is near a win (nearWin event).
const nearWinPieces = 2;

/// Men of a seat that Fér hra may leave out (one back row).
const maxFewer = 4;

/// The start board without [fewerA] men of seat A and [fewerB] of seat B (version 3): each seat loses men from its
/// own back row, left to right as that seat sees it (B: squares 0, 1, …; A: 31, 30, …).
String boardWithout(String gtt, int fewerA, int fewerB) {
  final b = gtt.split('');
  for (var k = 0; k < fewerB.clamp(0, maxFewer); k++) {
    b[k] = '.';
  }
  for (var k = 0; k < fewerA.clamp(0, maxFewer); k++) {
    b[31 - k] = '.';
  }
  return b.join();
}

class DamaTable extends TableRules<DamaV2State, DamaV2Action, DamaV2Result> {
  final DamaRules gtt = DamaRules();

  @override
  String get id => 'dama';

  @override
  int get specVersion => 3;

  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  /// Vector form: GTT's `{aiDepth, aiErrorPct, quietLimit, fastPlies}` and optional `fewer: {a, b}` (version 3).
  @override
  DamaV2State init(Map<String, Object?> config, int seed) {
    final fewer = (config['fewer'] as Map?)?.cast<String, Object?>() ?? const {};
    return start(
      DamaConfig.fromJson(config),
      seed,
      fewerA: (fewer['a'] as int?) ?? 0,
      fewerB: (fewer['b'] as int?) ?? 0,
    );
  }

  /// Starts a game; Fér hra leaves out [fewerA] men of seat A and [fewerB] of seat B (at most [maxFewer]).
  DamaV2State start(DamaConfig config, int seed, {int fewerA = 0, int fewerB = 0}) {
    final s = gtt.start(config, seed);
    final a = fewerA.clamp(0, maxFewer), b = fewerB.clamp(0, maxFewer);
    if (a == 0 && b == 0) return DamaV2State(s);
    return DamaV2State(s.copyWith(board: boardWithout(s.board, a, b)), fewerA: a, fewerB: b);
  }

  @override
  Seat? toMove(DamaV2State s) => s.over ? null : s.turn;

  @override
  List<DamaV2Action> legalActions(DamaV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [for (final a in gtt.legalActions(s.inner)) DamaV2Action(seat, a.path)];
  }

  @override
  DamaV2State apply(DamaV2State s, DamaV2Action action) {
    try {
      return s.next(gtt.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's search is side-symmetric, so it decides for either seat (B in solo, A for hints).
  @override
  DamaV2Action aiAction(DamaV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return DamaV2Action(seat, gtt.aiAction(s.inner, level, ai).path);
  }

  @override
  DamaV2Result? result(DamaV2State s) {
    final r = gtt.result(s.inner);
    return r == null ? null : DamaV2Result(r, s.board, fewerA: s.fewerA, fewerB: s.fewerB);
  }

  @override
  List<GameEvent> events(DamaV2State prev, DamaV2Action action, DamaV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null) {
      final path = action.path;
      final from = path.first, to = path.last;
      out.add(GameEvent(GameEventType.moved, seat: seat, pieces: [from], cells: path));
      final before = prev.board, after = next.board;
      for (var i = 0; i < 32; i++) {
        if (i != from && before[i] != '.' && after[i] == '.') {
          out.add(GameEvent(GameEventType.captured, seat: seat, pieces: [from], cells: [i]));
        }
      }
      if (before[from] == before[from].toLowerCase() && after[to] == after[to].toUpperCase()) {
        out.add(GameEvent(GameEventType.promoted, seat: seat, pieces: [from], cells: [to]));
      }
      final left = _count(after, seat.other.id);
      if (!next.over && left <= nearWinPieces && _count(before, seat.other.id) > nearWinPieces) {
        out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
    }
    if (next.over) {
      final w = next.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    } else {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Dáma has no hidden information: every seat sees the whole state.
  @override
  Map<String, Object?> view(DamaV2State s, Seat? seat) => s.toJson();

  @override
  HintReason explain(DamaV2State s, DamaV2Action action) {
    final next = apply(s, action);
    if (_count(next.board, s.turn.other.id) < _count(s.board, s.turn.other.id)) return HintReason.capture;
    if (next.over) return HintReason.generic;
    final to = action.path.last;
    for (final reply in legalActions(next, next.turn)) {
      final after = apply(next, reply);
      if (after.board[to] == '.') return HintReason.risk;
    }
    return next.board[to] != s.board[action.path.first] ? HintReason.develop : HintReason.safe;
  }

  @override
  DamaV2Action actionFromJson(Map<String, Object?> j) => j['by'] == 'timeout'
      ? const DamaV2Action.timeout()
      : DamaV2Action(Seat.fromId(j['by'] as String), List.unmodifiable((j['path'] as List).cast<int>()));

  @override
  Map<String, Object?> actionToJson(DamaV2Action a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(DamaV2State s) => s.toJson();

  /// True when the seat to move must capture (UI hint).
  bool mustCaptureNow(DamaV2State s) => mustCapture(s.inner);
}
