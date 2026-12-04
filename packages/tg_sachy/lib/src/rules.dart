import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'board.dart';

/// Šachy, specs/games/sachy.md version 1. Pure Dart: no Flutter here (a test checks it).

const fullStart =
    'rnbqkbnr'
    'pppppppp'
    '................................'
    'PPPPPPPP'
    'RNBQKBNR';
const juniorStart =
    'rnbqk'
    'ppppp'
    '..........'
    'PPPPP'
    'RNBQK';

/// Fér hra (specs/games/sachy.md "Průvodce"): columns of the back-row pieces a seat starts without, in order:
/// the knight on the b-file, then the rook on the a-file (classic knight and rook odds; same columns on the junior board).
const oddsColumns = [1, 0];

/// The standard start (full or junior) without [fewerA] pieces of seat A and [fewerB] of seat B (at most
/// [oddsColumns].length each), as a `start` board for [SachyConfig.start]. The rules stay as they are: a missing rook
/// simply has no castling right.
String oddsStart({required bool junior, int fewerA = 0, int fewerB = 0}) {
  final b = (junior ? juniorStart : fullStart).split('');
  final lastRow = b.length - (junior ? 5 : 8);
  for (var k = 0; k < fewerB.clamp(0, oddsColumns.length); k++) {
    b[oddsColumns[k]] = '.';
  }
  for (var k = 0; k < fewerA.clamp(0, oddsColumns.length); k++) {
    b[lastRow + oddsColumns[k]] = '.';
  }
  return b.join();
}

class SachyConfig {
  const SachyConfig({
    this.junior = false,
    this.aiDepth = const [1, 1, 2, 3, 4],
    this.aiErrorPct = const [40, 20, 10, 4, 0],
    this.aiNodes = 30000,
    this.drawHalfmoves = 100,
    this.start = '',
  });

  factory SachyConfig.fromJson(Map<String, Object?> j) => SachyConfig(
    junior: j['junior'] as bool? ?? false,
    aiDepth: (j['aiDepth'] as List?)?.cast<int>() ?? const [1, 1, 2, 3, 4],
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [40, 20, 10, 4, 0],
    aiNodes: j['aiNodes'] as int? ?? 30000,
    drawHalfmoves: j['drawHalfmoves'] as int? ?? 100,
    start: j['start'] as String? ?? '',
  );

  final bool junior;
  final List<int> aiDepth, aiErrorPct;
  final int aiNodes, drawHalfmoves;

  /// A board to start from instead of the standard position (tests and vectors); empty = standard.
  final String start;

  int get w => junior ? 5 : 8;
  int get h => junior ? 6 : 8;

  Map<String, Object?> toJson() => {
    'junior': junior,
    'aiDepth': aiDepth,
    'aiErrorPct': aiErrorPct,
    'aiNodes': aiNodes,
    'drawHalfmoves': drawHalfmoves,
    if (start.isNotEmpty) 'start': start,
  };
}

/// Why the game ended (`reason`); [none] while it runs.
enum SachyEnd { none, mate, stalemate, repetition, fifty, material, timeout }

class SachyState {
  const SachyState({
    required this.config,
    required this.board,
    required this.turn,
    required this.castle,
    required this.ep,
    required this.half,
    required this.plies,
    required this.seen,
    required this.end,
    required this.winner,
    required this.rng,
  });

  final SachyConfig config;

  /// W × H characters by rows from seat B's edge: `PNBRQK` seat A, `pnbrqk` seat B, `.` empty.
  final String board;
  final Seat turn;
  final int castle, ep, half, plies;

  /// Position keys since the last capture or pawn move, the current one last.
  final List<int> seen;
  final SachyEnd end;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  bool get over => end != SachyEnd.none;
  int get w => config.w;
  int get h => config.h;

  Pos get pos => Pos(
    w,
    h,
    [for (var i = 0; i < board.length; i++) pieceOf(board[i])],
    turn == Seat.a ? 1 : -1,
    castle,
    ep,
    half,
    full: !config.junior,
  );
}

/// `{by, from, to}` or `{by: timeout}`.
class SachyAction {
  const SachyAction(Seat this.by, this.from, this.to);
  const SachyAction.timeout() : by = null, from = -1, to = -1;

  final Seat? by;
  final int from, to;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'from': from, 'to': to};

  @override
  bool operator ==(Object other) => other is SachyAction && other.by == by && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(by, from, to);

  @override
  String toString() => toJson().toString();
}

class SachyResult extends TableResult {
  SachyResult(this.winner, this.plies, this.end);

  @override
  final Seat? winner;
  final int plies;
  final SachyEnd end;

  @override
  int get scoreA => winner == Seat.a ? 1 : 0;
  @override
  int get scoreB => winner == Seat.b ? 1 : 0;
  @override
  int get stars => switch (winner) {
    Seat.a => end == SachyEnd.mate ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies, 'reason': end.name};
}

/// FNV-1a (32 bits) of `board|turn|castle|ep` (spec "Stav", `seen`).
int positionKey(String board, Seat turn, int castle, int ep) {
  var h = 0x811C9DC5;
  for (final u in '$board|${turn.id}|${castleToString(castle)}|$ep'.codeUnits) {
    h = ((h ^ u) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

class SachyRules extends TableRules<SachyState, SachyAction, SachyResult> {
  @override
  String get id => 'sachy';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  SachyState init(Map<String, Object?> config, int seed) {
    final c = SachyConfig.fromJson(config);
    final board = c.start.isNotEmpty ? c.start : (c.junior ? juniorStart : fullStart);
    if (board.length != c.w * c.h) throw ArgumentError('start must have ${c.w * c.h} squares');
    var castle = 0;
    if (!c.junior) {
      if (board[60] == 'K' && board[63] == 'R') castle |= castleAK;
      if (board[60] == 'K' && board[56] == 'R') castle |= castleAQ;
      if (board[4] == 'k' && board[7] == 'r') castle |= castleBK;
      if (board[4] == 'k' && board[0] == 'r') castle |= castleBQ;
    }
    return SachyState(
      config: c,
      board: board,
      turn: Seat.a,
      castle: castle,
      ep: -1,
      half: 0,
      plies: 0,
      seen: [positionKey(board, Seat.a, castle, -1)],
      end: SachyEnd.none,
      winner: null,
      rng: Prng(seed).state,
    );
  }

  @override
  Seat? toMove(SachyState s) => s.over ? null : s.turn;

  @override
  List<SachyAction> legalActions(SachyState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final m in s.pos.legal()) SachyAction(seat, mvFrom(m), mvTo(m))];

  @override
  SachyState apply(SachyState s, SachyAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _timeout(s);
    final p = s.pos;
    final m = mv(a.from, a.to);
    if (a.by != s.turn || a.from < 0 || a.to < 0 || !p.legal().contains(m)) throw IllegalAction(id, a.toJson());
    final q = p.play(m);
    final board = String.fromCharCodes([for (final x in q.sq) charOf(x).codeUnitAt(0)]);
    final turn = s.turn.other;
    final key = positionKey(board, turn, q.castle, q.ep);
    final seen = [if (q.half > 0) ...s.seen, key];
    var end = SachyEnd.none;
    Seat? winner;
    if (q.legal().isEmpty) {
      end = q.inCheck ? SachyEnd.mate : SachyEnd.stalemate;
      if (q.inCheck) winner = s.turn;
    } else if (q.insufficient) {
      end = SachyEnd.material;
    } else if (seen.where((k) => k == key).length >= 3) {
      end = SachyEnd.repetition;
    } else if (q.half >= s.config.drawHalfmoves) {
      end = SachyEnd.fifty;
    }
    return SachyState(
      config: s.config,
      board: board,
      turn: turn,
      castle: q.castle,
      ep: q.ep,
      half: q.half,
      plies: s.plies + 1,
      seen: seen,
      end: end,
      winner: winner,
      rng: s.rng,
    );
  }

  /// The time cap: more material wins, equal is a draw.
  SachyState _timeout(SachyState s) {
    final p = s.pos;
    final a = p.material(1), b = p.material(-1);
    return SachyState(
      config: s.config,
      board: s.board,
      turn: s.turn,
      castle: s.castle,
      ep: s.ep,
      half: s.half,
      plies: s.plies,
      seen: s.seen,
      end: SachyEnd.timeout,
      winner: a > b ? Seat.a : (b > a ? Seat.b : null),
      rng: s.rng,
    );
  }

  @override
  SachyResult? result(SachyState s) => s.over ? SachyResult(s.winner, s.plies, s.end) : null;

  @override
  SachyAction aiAction(SachyState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final p = s.pos;
    final legal = p.legal();
    final err = s.config.aiErrorPct[level - 1];
    final m = ai.nextInt(100) < err
        ? legal[ai.nextInt(legal.length)]
        : searchBest(p, legal, s.config.aiDepth[level - 1], s.config.aiNodes);
    return SachyAction(seat, mvFrom(m), mvTo(m));
  }

  @override
  List<GameEvent> events(SachyState prev, SachyAction a, SachyState next) {
    if (a.by == null) return [_endEvent(next)];
    final p = prev.pos;
    final m = mv(a.from, a.to);
    final by = a.by!;
    final cells = [a.from, a.to];
    if (p.isCastle(m)) {
      final (rf, rt) = p.castleRook(m);
      cells.addAll([rf, rt]);
    }
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: by, pieces: [a.from], cells: cells),
    ];
    final cap = p.capturedSquare(m);
    if (cap >= 0) out.add(GameEvent(GameEventType.captured, seat: by, pieces: [cap], cells: [cap]));
    if (p.promotes(m)) out.add(GameEvent(GameEventType.promoted, seat: by, pieces: [a.to], cells: [a.to]));
    final q = next.pos;
    if (q.inCheck) out.add(GameEvent(GameEventType.threatened, seat: by, cells: [q.kingOf(q.side)]));
    out.add(next.over ? _endEvent(next) : GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(SachyState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(SachyState s, SachyAction action) {
    if (action.by == null) return HintReason.generic;
    final p = s.pos;
    final m = mv(action.from, action.to);
    if (p.capturedSquare(m) >= 0) return HintReason.capture;
    if (p.play(m).inCheck) return HintReason.threat;
    if (p.isCastle(m)) return HintReason.safe;
    final q = p.play(m);
    if (p.attacked(action.from, -p.side) && !q.attacked(action.to, p.side == 1 ? -1 : 1)) return HintReason.safe;
    final kind = p.sq[action.from].abs();
    final home = p.side == 1 ? s.h - 1 : 0;
    if ((kind == knight || kind == bishop) && action.from ~/ s.w == home) return HintReason.develop;
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(SachyState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..remove('seen');

  @override
  SachyAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const SachyAction.timeout();
    return SachyAction(Seat.fromId(json['by'] as String), json['from'] as int, json['to'] as int);
  }

  @override
  Map<String, Object?> actionToJson(SachyAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(SachyState s) => {
    'board': s.board,
    'turn': s.turn.id,
    'castle': castleToString(s.castle),
    'ep': s.ep,
    'half': s.half,
    'plies': s.plies,
    'seen': s.seen,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'reason': s.over ? s.end.name : '',
    'rng': s.rng,
  };
}
