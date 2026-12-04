import 'package:table_api/table_api.dart';

import 'model.dart';

export 'model.dart';

/// Člověče, nezlob se, specs/games/clovece.md version 1. Pure Dart: no Flutter here (a test checks it).
class CloveceRules extends TableRules<CloveceState, CloveceAction, CloveceResult> {
  @override
  String get id => 'clovece';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  CloveceState init(Map<String, Object?> config, int seed) {
    final c = CloveceConfig.fromJson(config);
    List<int> start(Seat s) => List.unmodifiable(c.start?[s] ?? List.filled(c.figures, -1));
    return CloveceState(
      config: c,
      a: start(Seat.a),
      b: start(Seat.b),
      turn: Seat.a,
      moving: false,
      roll: 0,
      sixes: 0,
      tries: 0,
      plies: 0,
      over: false,
      winner: null,
      rng: Prng((seed ^ 0x2C1E7E5) & 0xFFFFFFFF).state,
    );
  }

  @override
  Seat? toMove(CloveceState s) => s.over ? null : s.turn;

  /// Figures of [seat] that can move by [v], each with its target progress, ordered by figure index.
  static List<(int, int)> moves(CloveceState s, Seat seat, int v) {
    final mine = s.of(seat);
    final out = <(int, int)>[];
    var entered = false;
    for (var i = 0; i < mine.length; i++) {
      final p = mine[i];
      final int t;
      if (p < 0) {
        if (v != 6 || entered) continue;
        entered = true;
        t = 0;
      } else {
        t = p + v;
      }
      if (t > lastProgress || mine.contains(t)) continue;
      out.add((i, t));
    }
    return out;
  }

  static bool _onlySix(CloveceState s, Seat seat) {
    for (var v = 1; v <= 5; v++) {
      if (moves(s, seat, v).isNotEmpty) return false;
    }
    return true;
  }

  @override
  List<CloveceAction> legalActions(CloveceState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    if (!s.moving) return [CloveceAction.roll(seat)];
    return [for (final (i, _) in moves(s, seat, s.roll)) CloveceAction.move(seat, i)];
  }

  @override
  CloveceState apply(CloveceState s, CloveceAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.op == CloveceOp.timeout) return _timeout(s);
    if (a.by != s.turn || !legalActions(s, s.turn).contains(a)) throw IllegalAction(id, a.toJson());
    return a.op == CloveceOp.roll ? _roll(s) : _move(s, a.piece);
  }

  CloveceState _roll(CloveceState s) {
    final onlySix = _onlySix(s, s.turn);
    final r = Prng(s.rng);
    final v = r.nextInt(6) + 1;
    final sixes = s.sixes + (v == 6 ? 1 : 0);
    if (moves(s, s.turn, v).isNotEmpty) return s.copy(moving: true, roll: v, sixes: sixes, rng: r.state);
    if (v == 6 && sixes < s.config.maxSixes) return s.copy(roll: v, sixes: sixes, tries: 0, rng: r.state);
    if (v != 6 && onlySix && s.tries + 1 < s.config.tries) {
      return s.copy(roll: v, sixes: sixes, tries: s.tries + 1, rng: r.state);
    }
    return _pass(s.copy(roll: v, rng: r.state));
  }

  /// Hands the turn over; keeps [plies] (the caller's copy counted the action).
  CloveceState _pass(CloveceState s) => CloveceState(
    config: s.config,
    a: s.a,
    b: s.b,
    turn: s.turn.other,
    moving: false,
    roll: s.roll,
    sixes: 0,
    tries: 0,
    plies: s.plies,
    over: false,
    winner: null,
    rng: s.rng,
  );

  CloveceState _move(CloveceState s, int i) {
    final seat = s.turn;
    final t = moves(s, seat, s.roll).firstWhere((m) => m.$1 == i).$2;
    final mine = [...s.of(seat)]..[i] = t;
    final theirs = [...s.of(seat.other)];
    final j = victim(s, seat, t);
    if (j >= 0) theirs[j] = -1;
    final na = seat == Seat.a ? mine : theirs, nb = seat == Seat.a ? theirs : mine;
    if (mine.every((p) => p >= trackLen)) {
      return s.copy(a: na, b: nb, moving: false, over: true, winner: seat);
    }
    final next = s.copy(a: na, b: nb, moving: false, tries: 0);
    return s.roll == 6 && s.sixes < s.config.maxSixes ? next : _pass(next);
  }

  /// Index of the opponent figure on target progress [t] of [seat], or −1.
  static int victim(CloveceState s, Seat seat, int t) {
    if (t < 0 || t >= trackLen) return -1;
    final abs = absOf(seat, t);
    final theirs = s.of(seat.other);
    for (var j = 0; j < theirs.length; j++) {
      if (theirs[j] >= 0 && theirs[j] < trackLen && absOf(seat.other, theirs[j]) == abs) return j;
    }
    return -1;
  }

  CloveceState _timeout(CloveceState s) {
    int key(Seat x) => s.home(x) * 1000 + s.of(x).fold(0, (sum, p) => sum + p + 1);
    final ka = key(Seat.a), kb = key(Seat.b);
    final w = ka == kb ? null : (ka > kb ? Seat.a : Seat.b);
    return CloveceState(
      config: s.config,
      a: s.a,
      b: s.b,
      turn: s.turn,
      moving: false,
      roll: s.roll,
      sixes: s.sixes,
      tries: s.tries,
      plies: s.plies + 1,
      over: true,
      winner: w,
      rng: s.rng,
    );
  }

  @override
  CloveceResult? result(CloveceState s) =>
      s.over ? CloveceResult(s.winner, s.home(Seat.a), s.home(Seat.b), s.plies) : null;

  /// True when an opponent of [seat] could land on track progress [t] of [seat] with one roll.
  static bool threatened(CloveceState s, Seat seat, int t, {int ignore = -1}) {
    if (t < 0 || t >= trackLen) return false;
    final abs = absOf(seat, t);
    final opp = seat.other;
    final theirs = s.of(opp);
    for (var j = 0; j < theirs.length; j++) {
      final p = theirs[j];
      if (p < 0) {
        if (abs == absOf(opp, 0)) return true;
        continue;
      }
      if (p >= trackLen || j == ignore) continue;
      final d = (abs - absOf(opp, p)) % trackLen;
      if (d >= 1 && d <= 6 && p + d < trackLen) return true;
    }
    return false;
  }

  /// Score of moving figure [i] to [t] (spec "AI").
  static int score(CloveceState s, Seat seat, int i, int t, int level) {
    final from = s.of(seat)[i];
    final j = victim(s, seat, t);
    var v = t;
    if (j >= 0) v += 1000;
    if (t >= trackLen && from < trackLen) v += 600;
    if (from < 0) v += 400;
    if (level >= s.config.aiSafetyFrom) {
      if (threatened(s, seat, from)) v += 200;
      if (threatened(s, seat, t, ignore: j)) v -= 150;
    }
    return v;
  }

  @override
  CloveceAction aiAction(CloveceState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (!s.moving) return CloveceAction.roll(seat);
    final ms = moves(s, seat, s.roll);
    if (ms.length == 1) return CloveceAction.move(seat, ms.first.$1);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return CloveceAction.move(seat, ms[ai.nextInt(ms.length)].$1);
    var best = ms.first;
    var bestV = score(s, seat, best.$1, best.$2, level);
    for (final m in ms.skip(1)) {
      final v = score(s, seat, m.$1, m.$2, level);
      if (v > bestV) {
        bestV = v;
        best = m;
      }
    }
    return CloveceAction.move(seat, best.$1);
  }

  @override
  List<GameEvent> events(CloveceState prev, CloveceAction a, CloveceState next) {
    final out = <GameEvent>[];
    final seat = a.by;
    if (seat == null) {
      return [
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      ];
    }
    if (a.op == CloveceOp.roll) {
      final v = next.roll;
      out.add(GameEvent(GameEventType.rolled, seat: seat, detail: v == 6 ? 'special' : (v >= 4 ? 'high' : 'low')));
      if (!next.moving) out.add(GameEvent(GameEventType.missed, seat: seat));
    } else {
      final from = prev.of(seat)[a.piece], to = next.of(seat)[a.piece];
      out.add(
        GameEvent(
          GameEventType.moved,
          seat: seat,
          pieces: [pieceId(seat, a.piece)],
          cells: [cellOf(seat, a.piece, from), cellOf(seat, a.piece, to)],
        ),
      );
      final j = victim(prev, seat, to);
      if (j >= 0) {
        out.add(
          GameEvent(
            GameEventType.captured,
            seat: seat,
            pieces: [pieceId(seat.other, j)],
            cells: [cellOf(seat, a.piece, to)],
          ),
        );
      }
      if (to >= trackLen && from < trackLen) {
        out.add(GameEvent(GameEventType.scored, seat: seat, pieces: [pieceId(seat, a.piece)]));
        if (next.home(seat) == next.of(seat).length - 1) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      }
      if (next.over) out.add(GameEvent(GameEventType.won, seat: seat));
    }
    if (!next.over && next.turn != prev.turn) out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  @override
  HintReason explain(CloveceState s, CloveceAction action) {
    if (action.op != CloveceOp.move || !s.moving) return HintReason.generic;
    final seat = action.by!;
    final from = s.of(seat)[action.piece];
    final t = moves(s, seat, s.roll).firstWhere((m) => m.$1 == action.piece, orElse: () => (-1, -1)).$2;
    if (t < 0) return HintReason.generic;
    final j = victim(s, seat, t);
    if (j >= 0) return HintReason.capture;
    if (t >= trackLen && from < trackLen) return HintReason.score;
    if (from < 0) return HintReason.develop;
    if (threatened(s, seat, from) && !threatened(s, seat, t)) return HintReason.safe;
    if (threatened(s, seat, t)) return HintReason.risk;
    return HintReason.generic;
  }

  @override
  Map<String, Object?> view(CloveceState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  CloveceAction actionFromJson(Map<String, Object?> json) {
    final by = json['by'] as String;
    if (by == 'timeout') return const CloveceAction.timeout();
    final seat = Seat.fromId(by);
    return json['op'] == 'roll' ? CloveceAction.roll(seat) : CloveceAction.move(seat, json['piece'] as int);
  }

  @override
  Map<String, Object?> actionToJson(CloveceAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(CloveceState s) => {
    'a': s.a,
    'b': s.b,
    'turn': s.turn.id,
    'phase': s.moving ? 'move' : 'roll',
    'roll': s.roll,
    'sixes': s.sixes,
    'tries': s.tries,
    'plies': s.plies,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
