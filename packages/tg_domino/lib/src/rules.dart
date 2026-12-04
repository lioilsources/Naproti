import 'package:table_api/table_api.dart';

import 'ai.dart';
import 'model.dart';

export 'model.dart';

/// Domino, specs/games/domino.md version 1: the draw game with a double-six set. Pure Dart: no Flutter here.
class DominoRules extends TableRules<DominoState, DominoAction, DominoResult> {
  @override
  String get id => 'domino';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  DominoState init(Map<String, Object?> config, int seed) {
    final c = DominoConfig.fromJson(config);
    final empty = DominoState(
      config: c,
      hands: const {Seat.a: [], Seat.b: []},
      boneyard: const [],
      line: const [],
      origin: 0,
      turn: Seat.a,
      round: 0,
      wins: const {Seat.a: 0, Seat.b: 0},
      lacks: const {Seat.a: 0, Seat.b: 0},
      plays: 0,
      lastRound: null,
      over: false,
      winner: null,
      rng: seed,
    );
    return _deal(empty, 0, Prng(seed));
  }

  DominoState _deal(DominoState s, int round, Prng r) {
    final deck = r.shuffle([for (var i = 0; i < dominoTiles; i++) i]);
    final n = s.config.hand;
    return DominoState(
      config: s.config,
      hands: {Seat.a: deck.sublist(0, n)..sort(), Seat.b: deck.sublist(n, 2 * n)..sort()},
      boneyard: deck.sublist(2 * n),
      line: const [],
      origin: 0,
      turn: round.isEven ? Seat.a : Seat.b,
      round: round,
      wins: s.wins,
      lacks: const {Seat.a: 0, Seat.b: 0},
      plays: s.plays,
      lastRound: s.lastRound,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(DominoState s) => s.over ? null : s.turn;

  /// Plays of [hand] onto [line], in spec order (tile id, then `l` before `r`).
  static List<(int, bool)> plays(List<int> hand, List<(int, int)> line) {
    final out = <(int, bool)>[];
    for (final id in hand) {
      if (line.isEmpty) {
        out.add((id, true));
        continue;
      }
      final (lo, hi) = dominoTile(id);
      final l = line.first.$1, r = line.last.$2;
      if (lo == l || hi == l) out.add((id, false));
      if (lo == r || hi == r) out.add((id, true));
    }
    return out;
  }

  @override
  List<DominoAction> legalActions(DominoState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    final p = plays(s.hands[seat]!, s.line);
    if (p.isNotEmpty) return [for (final (id, right) in p) DominoAction.play(seat, id, right)];
    return [s.boneyard.isEmpty ? DominoAction.pass(seat) : DominoAction.draw(seat)];
  }

  static int _bits(DominoState s) => s.line.isEmpty ? 0 : (1 << s.leftEnd!) | (1 << s.rightEnd!);

  @override
  DominoState apply(DominoState s, DominoAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return s.copy(over: true, winner: _leader(s, s.wins, s.hands));
    if (!legalActions(s, a.by!).contains(a)) throw IllegalAction(id, a.toJson());
    final seat = a.by!;
    switch (a.op) {
      case DominoOp.draw:
        final hand = [...s.hands[seat]!, s.boneyard.first]..sort();
        return _afterMove(
          s.copy(
            hands: {...s.hands, seat: hand},
            boneyard: s.boneyard.sublist(1),
            lacks: {...s.lacks, seat: s.lacks[seat]! | _bits(s)},
          ),
        );
      case DominoOp.pass:
        return s.copy(turn: seat.other, lacks: {...s.lacks, seat: s.lacks[seat]! | _bits(s)});
      case DominoOp.play:
        final next = s.copy(
          hands: {
            ...s.hands,
            seat: [...s.hands[seat]!]..remove(a.tile),
          },
          line: placed(s.line, a.tile, a.right),
          origin: s.line.isNotEmpty && !a.right ? s.origin + 1 : s.origin,
          turn: seat.other,
          plays: s.plays + 1,
        );
        if (next.hands[seat]!.isEmpty) return _endRound(next, seat, blocked: false);
        return _afterMove(next);
    }
  }

  /// [line] with tile [id] placed at the right (or left) end, turned so the halves match.
  static List<(int, int)> placed(List<(int, int)> line, int id, bool right) {
    final (lo, hi) = dominoTile(id);
    if (line.isEmpty) return [(lo, hi)];
    if (right) return [...line, line.last.$2 == lo ? (lo, hi) : (hi, lo)];
    return [line.first.$1 == hi ? (lo, hi) : (hi, lo), ...line];
  }

  /// The round ends blocked when the boneyard is empty and nobody can play.
  DominoState _afterMove(DominoState s) {
    if (s.boneyard.isNotEmpty) return s;
    if (Seat.values.any((p) => plays(s.hands[p]!, s.line).isNotEmpty)) return s;
    return _endRound(s, _fewer(s.hands), blocked: true);
  }

  /// Fewer tiles, then fewer pips; null when equal.
  static Seat? _fewer(Map<Seat, List<int>> hands) {
    final a = hands[Seat.a]!, b = hands[Seat.b]!;
    if (a.length != b.length) return a.length < b.length ? Seat.a : Seat.b;
    int pips(List<int> h) => h.fold(0, (t, id) => t + dominoPips(id));
    final pa = pips(a), pb = pips(b);
    return pa == pb ? null : (pa < pb ? Seat.a : Seat.b);
  }

  static Seat? _leader(DominoState s, Map<Seat, int> wins, Map<Seat, List<int>> hands) {
    final a = wins[Seat.a]!, b = wins[Seat.b]!;
    if (a != b) return a > b ? Seat.a : Seat.b;
    return _fewer(hands);
  }

  DominoState _endRound(DominoState s, Seat? w, {required bool blocked}) {
    final wins = w == null ? s.wins : {...s.wins, w: s.wins[w]! + 1};
    final end = DominoRoundEnd(line: s.line, origin: s.origin, hands: s.hands, winner: w, blocked: blocked);
    final done = s.copy(wins: wins, lastRound: end);
    if (w != null && wins[w]! >= s.config.target) return done.copy(over: true, winner: w);
    return _deal(done, s.round + 1, Prng(s.rng));
  }

  @override
  DominoResult? result(DominoState s) => s.over ? DominoResult(s.winner, s.wins) : null;

  @override
  DominoAction aiAction(DominoState s, Seat seat, int level, Prng ai) {
    final legal = legalActions(s, seat);
    if (legal.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (legal.length == 1) return legal.single;
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) return legal[ai.nextInt(legal.length)];
    return dominoBest(view(s, seat), seat, level, legal);
  }

  @override
  List<GameEvent> events(DominoState prev, DominoAction a, DominoState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final out = <GameEvent>[
      a.op == DominoOp.play
          ? GameEvent(GameEventType.matched, seat: seat, pieces: [a.tile], detail: a.right ? 'r' : 'l')
          : GameEvent(GameEventType.missed, seat: seat, detail: a.op.name),
    ];
    final roundEnded = next.round != prev.round || next.over;
    if (roundEnded) {
      final end = next.lastRound!;
      if (end.blocked) out.add(const GameEvent(GameEventType.blocked));
      if (end.winner != null) out.add(GameEvent(GameEventType.scored, seat: end.winner, detail: 'round'));
      out.add(next.over ? _endEvent(next) : GameEvent(GameEventType.turnPassed, seat: next.turn));
      return out;
    }
    if (a.op == DominoOp.play) {
      if (next.hands[seat]!.length == 1) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      if (plays(next.hands[seat.other]!, next.line).isEmpty) out.add(GameEvent(GameEventType.blocked, seat: seat));
    }
    if (next.turn != prev.turn) out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    return out;
  }

  GameEvent _endEvent(DominoState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  HintReason explain(DominoState s, DominoAction action) {
    if (action.by == null || action.op != DominoOp.play) return HintReason.generic;
    if (s.hands[action.by!]!.length == 1) return HintReason.score;
    final line = placed(s.line, action.tile, action.right);
    final lacks = s.lacks[action.by!.other]!;
    final bits = (1 << line.first.$1) | (1 << line.last.$2);
    return lacks & bits != 0 ? HintReason.block : HintReason.generic;
  }

  /// Only what [seat] may see (spec "Stav"): the other hand as `-1`s, the boneyard as a count.
  @override
  Map<String, Object?> view(DominoState s, Seat? seat) => {
    ...stateToJson(s)..remove('rng'),
    'hands': {
      for (final p in Seat.values) p.id: s.config.open || p == seat ? s.hands[p] : List.filled(s.hands[p]!.length, -1),
    },
    'boneyard': s.boneyard.length,
  };

  @override
  DominoAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const DominoAction.timeout();
    final by = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'play' => DominoAction.play(by, json['tile'] as int, json['end'] == 'r'),
      'draw' => DominoAction.draw(by),
      'pass' => DominoAction.pass(by),
      _ => throw FormatException('domino: unknown op ${json['op']}'),
    };
  }

  @override
  Map<String, Object?> actionToJson(DominoAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(DominoState s) => {
    'hands': {for (final p in Seat.values) p.id: s.hands[p]},
    'boneyard': s.boneyard,
    'line': [
      for (final (l, r) in s.line) [l, r],
    ],
    'origin': s.origin,
    'turn': s.turn.id,
    'round': s.round,
    'wins': {for (final p in Seat.values) p.id: s.wins[p]},
    'lacks': {for (final p in Seat.values) p.id: s.lacks[p]},
    'plays': s.plays,
    'lastRound': s.lastRound?.toJson(),
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
