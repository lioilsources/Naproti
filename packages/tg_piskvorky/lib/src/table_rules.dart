import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/piskvorky.md, version 3: the vendored GTT rules (rules.dart, version 2) behind contract v2,
/// plus the junior line length. GTT's `player` (`x`) is seat A, `ai` (`o`) is seat B. Pure Dart: no Flutter here.

/// The line length of the vendored rules (GTT: five or more in a row wins).
const gttLine = 5;

/// Board characters in v3: `a` seat A, `b` seat B, `.` empty.
String boardToV2(String gtt) => gtt.replaceAll('x', 'a').replaceAll('o', 'b');
String boardToGtt(String v2) => v2.replaceAll('a', 'x').replaceAll('b', 'o');

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;
String _markOf(Seat s) => s == Seat.a ? 'x' : 'o';

class PiskvorkyV2State {
  const PiskvorkyV2State(this.inner);

  final PiskvorkyState inner;

  String get board => boardToV2(inner.board);
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get moves => inner.moves;

  /// Null while running or after a draw.
  Seat? get winner => inner.winner == 'player' || inner.winner == 'ai' ? _seatOf(inner.winner) : null;

  Map<String, Object?> toJson() => {
    'board': board,
    'turn': turn.id,
    'moves': inner.moves,
    'over': inner.over,
    'winner': switch (inner.winner) {
      'player' => 'a',
      'ai' => 'b',
      final w => w,
    },
    'rng': inner.rng,
  };
}

/// `{by: a|b, cell}` or `{by: timeout}`.
class PiskvorkyV2Action {
  const PiskvorkyV2Action(Seat this.by, this.cell);
  const PiskvorkyV2Action.timeout() : by = null, cell = -1;

  /// Null for timeout.
  final Seat? by;
  final int cell;

  PiskvorkyAction get inner => by == null ? const PiskvorkyAction.timeout() : PiskvorkyAction(_sideOf(by!), cell);

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'cell': cell};

  @override
  bool operator ==(Object other) => other is PiskvorkyV2Action && other.by == by && other.cell == cell;

  @override
  int get hashCode => Object.hash(by, cell);

  @override
  String toString() => toJson().toString();
}

class PiskvorkyV2Result extends TableResult {
  PiskvorkyV2Result(this.inner, this.empty);

  final PiskvorkyResult inner;

  /// Empty cells at the end.
  final int empty;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// 10 per empty cell for the winner (GTT's score, for either seat).
  @override
  int get scoreA => winner == Seat.a ? empty * 10 : 0;
  @override
  int get scoreB => winner == Seat.b ? empty * 10 : 0;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'moves': inner.moves};
}

/// Whether a mark [m] on [cell] makes a run of [line] or more in some direction.
bool makesLine(String board, int size, int cell, String m, int line) {
  for (var d = 0; d < 4; d++) {
    if (runAt(board, size, cell, m, d).len >= line) return true;
  }
  return false;
}

/// Empty cells where a mark [m] would complete a line (GTT board characters).
List<int> winningCells(String board, int size, String m, int line) => [
  for (var i = 0; i < board.length; i++)
    if (board[i] == '.' && makesLine(board, size, i, m, line)) i,
];

/// The run of at least [line] marks through [cell] (cells ascending), or [] (UI highlight, `won` event).
List<int> lineThrough(String board, int size, int cell, int line) {
  final m = board[cell];
  if (m == '.') return const [];
  for (final (dr, dc) in const [(0, 1), (1, 0), (1, 1), (1, -1)]) {
    final r0 = cell ~/ size, c0 = cell % size;
    final out = [cell];
    for (final sg in const [1, -1]) {
      var r = r0 + dr * sg, c = c0 + dc * sg;
      while (r >= 0 && r < size && c >= 0 && c < size && board[r * size + c] == m) {
        out.add(r * size + c);
        r += dr * sg;
        c += dc * sg;
      }
    }
    if (out.length >= line) return out..sort();
  }
  return const [];
}

class PiskvorkyTable extends TableRules<PiskvorkyV2State, PiskvorkyV2Action, PiskvorkyV2Result> {
  final PiskvorkyRules gtt = PiskvorkyRules();

  PiskvorkyConfig? _config;
  PiskvorkyConfig get config => _config ?? (throw StateError('piskvorky: init first'));

  /// Marks in a row that win: 5 as in GTT, fewer in the junior variant.
  int line = gttLine;

  int get size => config.size;

  @override
  String get id => 'piskvorky';

  @override
  int get specVersion => 3;

  @override
  TurnModel get turnModel => TurnModel.turns;

  /// Vector form: GTT's `{size, aiErrorPct, defensePct, fastMoves}` and optional `line` (default 5).
  @override
  PiskvorkyV2State init(Map<String, Object?> config, int seed) =>
      start(PiskvorkyConfig.fromJson(config), seed, line: (config['line'] as int?) ?? gttLine);

  /// Starts from a config object (the UI reads tuning.yaml).
  PiskvorkyV2State start(PiskvorkyConfig c, int seed, {int line = gttLine}) {
    if (line < 3 || line > gttLine) throw ArgumentError.value(line, 'line', 'must be 3–$gttLine');
    _config = c;
    this.line = line;
    return PiskvorkyV2State(gtt.start(c, seed));
  }

  @override
  Seat? toMove(PiskvorkyV2State s) => s.over ? null : s.turn;

  @override
  List<PiskvorkyV2Action> legalActions(PiskvorkyV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [for (final a in gtt.legalActions(s.inner)) PiskvorkyV2Action(seat, a.cell)];
  }

  @override
  PiskvorkyV2State apply(PiskvorkyV2State s, PiskvorkyV2Action action) {
    final PiskvorkyState next;
    try {
      next = gtt.apply(s.inner, action.inner);
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
    // Junior: a shorter line wins too (also on the last empty cell, before GTT's full-board draw).
    final by = action.by;
    if (line < gttLine && by != null && next.winner != _sideOf(by)) {
      if (makesLine(next.board, size, action.cell, _markOf(by), line)) {
        return PiskvorkyV2State(next.copyWith(turn: _sideOf(by), over: true, winner: _sideOf(by)));
      }
    }
    return PiskvorkyV2State(next);
  }

  /// GTT's AI is side-symmetric (it plays the mark of `turn`), so it decides for either seat.
  @override
  PiskvorkyV2Action aiAction(PiskvorkyV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (line == gttLine) return PiskvorkyV2Action(seat, gtt.aiAction(s.inner, level, ai).cell);
    return PiskvorkyV2Action(seat, _shortLineAi(s.inner, seat, level, ai));
  }

  /// GTT's AI steps 1–4 with "a line of [line]" instead of five (junior).
  int _shortLineAi(PiskvorkyState s, Seat seat, int level, Prng ai) {
    final c = config;
    final lv = level.clamp(1, c.aiErrorPct.length);
    final err = c.aiErrorPct[lv - 1];
    final def = c.defensePct[lv.clamp(1, c.defensePct.length) - 1];
    final cand = candidates(s.board, c.size);
    final r = ai.nextInt(100);
    if (r < err) return cand[ai.nextInt(cand.length)];
    final own = _markOf(seat), opp = _markOf(seat.other);
    for (final p in cand) {
      if (makesLine(s.board, c.size, p, own, line)) return p;
    }
    for (final p in cand) {
      if (makesLine(s.board, c.size, p, opp, line)) return p;
    }
    var best = -1, bestCell = cand.first;
    for (final p in cand) {
      final v = attack(s.board, c.size, p, own) + (attack(s.board, c.size, p, opp) * def) ~/ 100;
      if (v > best) {
        best = v;
        bestCell = p;
      }
    }
    return bestCell;
  }

  @override
  PiskvorkyV2Result? result(PiskvorkyV2State s) {
    final r = gtt.result(s.inner);
    return r == null ? null : PiskvorkyV2Result(r, '.'.allMatches(s.inner.board).length);
  }

  @override
  List<GameEvent> events(PiskvorkyV2State prev, PiskvorkyV2Action action, PiskvorkyV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null) {
      final cell = action.cell;
      final me = _markOf(seat), them = _markOf(seat.other);
      out.add(GameEvent(GameEventType.moved, seat: seat, cells: [cell]));
      if (makesLine(prev.inner.board, size, cell, them, line)) {
        out.add(GameEvent(GameEventType.blocked, seat: seat, cells: [cell]));
      }
      if (!next.over && winningCells(prev.inner.board, size, me, line).isEmpty) {
        final threats = winningCells(next.inner.board, size, me, line);
        if (threats.isNotEmpty) out.add(GameEvent(GameEventType.nearWin, seat: seat, cells: threats));
      }
    }
    if (next.over) {
      final w = next.winner;
      out.add(
        w == null
            ? const GameEvent(GameEventType.draw)
            : GameEvent(
                GameEventType.won,
                seat: w,
                cells: seat == null ? const [] : lineThrough(next.inner.board, size, action.cell, line),
              ),
      );
    } else {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Piškvorky has no hidden information: every seat sees the whole state.
  @override
  Map<String, Object?> view(PiskvorkyV2State s, Seat? seat) => s.toJson()..remove('rng');

  @override
  HintReason explain(PiskvorkyV2State s, PiskvorkyV2Action action) {
    final seat = action.by;
    if (seat == null) return HintReason.generic;
    final b = s.inner.board;
    if (makesLine(b, size, action.cell, _markOf(seat), line)) return HintReason.generic;
    if (makesLine(b, size, action.cell, _markOf(seat.other), line)) return HintReason.block;
    final after = b.replaceRange(action.cell, action.cell + 1, _markOf(seat));
    if (winningCells(after, size, _markOf(seat), line).isNotEmpty) return HintReason.threat;
    return HintReason.generic;
  }

  @override
  PiskvorkyV2Action actionFromJson(Map<String, Object?> j) => j['by'] == 'timeout'
      ? const PiskvorkyV2Action.timeout()
      : PiskvorkyV2Action(Seat.fromId(j['by'] as String), j['cell'] as int);

  @override
  Map<String, Object?> actionToJson(PiskvorkyV2Action a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(PiskvorkyV2State s) => s.toJson();
}
