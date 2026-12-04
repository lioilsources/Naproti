import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/mlyn.md, version 3: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A (bottom), `ai` is seat B. Pure Dart: no Flutter here.

/// Board characters in v2: `a` stone of seat A, `b` of seat B, `.` empty (GTT uses `w` for the player).
String boardToV2(String gtt) => gtt.replaceAll('w', 'a');
String boardToGtt(String v2) => v2.replaceAll('a', 'w');

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

/// Stones of [seat] on a v2 board.
int stonesOn(String board, Seat seat) {
  var n = 0;
  for (var i = 0; i < board.length; i++) {
    if (board[i] == seat.id) n++;
  }
  return n;
}

class MlynV2State {
  const MlynV2State(this.inner, {this.fewerA = 0, this.fewerB = 0});

  final MlynState inner;

  /// Stones each seat starts without (Fér hra, version 3); the score counts only stones really taken.
  final int fewerA, fewerB;

  int fewer(Seat seat) => seat == Seat.a ? fewerA : fewerB;

  /// The next state of the same game.
  MlynV2State next(MlynState inner) => MlynV2State(inner, fewerA: fewerA, fewerB: fewerB);

  String get board => boardToV2(inner.board);
  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  int get plies => inner.plies;

  /// Stones [seat] still has to place.
  int hand(Seat seat) => inner.hand(_sideOf(seat));

  /// Stones on the board plus in hand.
  int stones(Seat seat) => stonesOn(board, seat) + hand(seat);

  /// True while either seat still places stones.
  bool get placing => inner.handPlayer > 0 || inner.handAi > 0;

  /// Null while running or after a draw.
  Seat? get winner => inner.winner == 'player' || inner.winner == 'ai' ? _seatOf(inner.winner) : null;

  Map<String, Object?> toJson() => {
    'board': board,
    'hand': {'a': inner.handPlayer, 'b': inner.handAi},
    'turn': turn.id,
    'plies': inner.plies,
    'quiet': inner.quiet,
    'over': inner.over,
    'winner': switch (inner.winner) {
      'player' => 'a',
      'ai' => 'b',
      final w => w,
    },
    'byPieces': inner.byPieces,
    'rng': inner.rng,
    if (fewerA > 0 || fewerB > 0) 'fewer': {'a': fewerA, 'b': fewerB},
  };
}

/// `{by: a|b, from, to, remove}` or `{by: timeout}`; `from = -1` places a stone, `remove = -1` takes none.
class MlynV2Action {
  const MlynV2Action(Seat this.by, this.from, this.to, this.remove);
  const MlynV2Action.timeout() : by = null, from = -1, to = -1, remove = -1;

  /// Null for timeout.
  final Seat? by;
  final int from, to, remove;

  bool get places => from < 0;

  MlynAction get inner => by == null ? const MlynAction.timeout() : MlynAction(_sideOf(by!), from, to, remove);

  Map<String, Object?> toJson() =>
      by == null ? {'by': 'timeout'} : {'by': by!.id, 'from': from, 'to': to, 'remove': remove};

  @override
  bool operator ==(Object other) =>
      other is MlynV2Action && other.by == by && other.from == from && other.to == to && other.remove == remove;

  @override
  int get hashCode => Object.hash(by, from, to, remove);

  @override
  String toString() => toJson().toString();
}

class MlynV2Result extends TableResult {
  MlynV2Result(this.inner, this.state);

  final MlynResult inner;
  final MlynV2State state;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// 100 per stone the other seat lost (on the board and in hand); stones left out by Fér hra do not count.
  @override
  int get scoreA => 100 * (9 - state.fewerB - state.stones(Seat.b));
  @override
  int get scoreB => 100 * (9 - state.fewerA - state.stones(Seat.a));
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'byPieces': inner.byPieces, 'plies': inner.plies};
}

/// Stones (board and hand) at or below which the other seat is near a win (nearWin event).
const nearWinStones = 3;

/// Stones of a seat that Fér hra may leave out of the hand (six stay, so a seat can still make mills and lose
/// only by the usual rules).
const maxFewer = 3;

/// The first mill in spec order through [point] that [seat] fully holds on [board], or null.
List<int>? millAt(String board, int point, Seat seat) {
  for (final m in mills) {
    if (m.contains(point) && m.every((p) => board[p] == seat.id)) return m;
  }
  return null;
}

/// Points where [seat] has two stones of a mill and the third point is empty.
Set<int> openTwos(String board, Seat seat) => {
  for (final m in mills)
    if (m.where((p) => board[p] == seat.id).length == 2 && m.any((p) => board[p] == '.'))
      m.firstWhere((p) => board[p] == '.'),
};

class MlynTable extends TableRules<MlynV2State, MlynV2Action, MlynV2Result> {
  final MlynRules gtt = MlynRules();

  @override
  String get id => 'mlyn';

  @override
  int get specVersion => 3;

  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  /// Vector form: GTT's `{aiDepth, aiErrorPct, quietLimit, flying, star3Pieces}` and optional `fewer: {a, b}` (v3).
  @override
  MlynV2State init(Map<String, Object?> config, int seed) {
    final fewer = (config['fewer'] as Map?)?.cast<String, Object?>() ?? const {};
    return start(
      MlynConfig.fromJson(config),
      seed,
      fewerA: (fewer['a'] as int?) ?? 0,
      fewerB: (fewer['b'] as int?) ?? 0,
    );
  }

  /// Starts a game; Fér hra leaves [fewerA] stones of seat A and [fewerB] of seat B out of the hand
  /// (at most [maxFewer]).
  MlynV2State start(MlynConfig config, int seed, {int fewerA = 0, int fewerB = 0}) {
    final s = gtt.start(config, seed);
    final a = fewerA.clamp(0, maxFewer), b = fewerB.clamp(0, maxFewer);
    if (a == 0 && b == 0) return MlynV2State(s);
    return MlynV2State(
      s.copyWith(handPlayer: s.handPlayer - a, handAi: s.handAi - b),
      fewerA: a,
      fewerB: b,
    );
  }

  @override
  Seat? toMove(MlynV2State s) => s.over ? null : s.turn;

  @override
  List<MlynV2Action> legalActions(MlynV2State s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    return [for (final a in gtt.legalActions(s.inner)) MlynV2Action(seat, a.from, a.to, a.remove)];
  }

  @override
  MlynV2State apply(MlynV2State s, MlynV2Action action) {
    try {
      return s.next(gtt.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// GTT's search plays for the side to move, so it decides for either seat (B in solo, A for hints).
  @override
  MlynV2Action aiAction(MlynV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final a = gtt.aiAction(s.inner, level, ai);
    return MlynV2Action(seat, a.from, a.to, a.remove);
  }

  @override
  MlynV2Result? result(MlynV2State s) {
    final r = gtt.result(s.inner);
    return r == null ? null : MlynV2Result(r, s);
  }

  @override
  List<GameEvent> events(MlynV2State prev, MlynV2Action action, MlynV2State next) {
    final out = <GameEvent>[];
    final seat = action.by;
    if (seat != null) {
      final a = action;
      final fly = !a.places && !adjacency[a.from].contains(a.to);
      out.add(
        GameEvent(
          GameEventType.moved,
          seat: seat,
          pieces: a.places ? const [] : [a.from],
          cells: a.places ? [a.to] : [a.from, a.to],
          detail: a.places
              ? 'place'
              : fly
              ? 'fly'
              : 'slide',
        ),
      );
      final mill = millAt(next.board, a.to, seat);
      if (mill != null) {
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [a.to], cells: mill, detail: 'mill'));
      }
      if (a.remove >= 0) out.add(GameEvent(GameEventType.captured, seat: seat, pieces: [a.to], cells: [a.remove]));
      final other = seat.other;
      if (!next.over && next.stones(other) <= nearWinStones && prev.stones(other) > nearWinStones) {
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

  /// Mlýn has no hidden information: every seat sees the whole state.
  @override
  Map<String, Object?> view(MlynV2State s, Seat? seat) => s.toJson();

  /// capture (closes a mill), block (fills the other seat's open mill), threat (makes an open two),
  /// risk (the other seat can close a mill right after), otherwise safe.
  @override
  HintReason explain(MlynV2State s, MlynV2Action action) {
    final seat = s.turn;
    if (action.remove >= 0) return HintReason.capture;
    final next = apply(s, action);
    if (next.over) return HintReason.generic;
    if (openTwos(s.board, seat.other).contains(action.to)) return HintReason.block;
    for (final reply in legalActions(next, next.turn)) {
      if (reply.remove >= 0) return HintReason.risk;
    }
    final before = openTwos(s.board, seat), after = openTwos(next.board, seat);
    if (after.difference(before).isNotEmpty) return HintReason.threat;
    return HintReason.safe;
  }

  @override
  MlynV2Action actionFromJson(Map<String, Object?> j) => j['by'] == 'timeout'
      ? const MlynV2Action.timeout()
      : MlynV2Action(Seat.fromId(j['by'] as String), j['from'] as int, j['to'] as int, j['remove'] as int);

  @override
  Map<String, Object?> actionToJson(MlynV2Action a) => a.toJson();

  @override
  Map<String, Object?> stateToJson(MlynV2State s) => s.toJson();
}
