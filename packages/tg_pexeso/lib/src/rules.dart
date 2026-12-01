import 'package:table_api/table_api.dart';

/// Pexeso, specs/games/pexeso.md version 1. Pure Dart: no Flutter here (a test checks it).

/// Pictures available for the deck: 14 characters and 4 props (Sloty).
const pexesoPictures = 18;

class PexesoConfig {
  const PexesoConfig({
    this.cols = 4,
    this.rows = 6,
    this.aiMemory = const [2, 4, 6, 10, 36],
    this.aiRecallPct = const [50, 65, 80, 90, 100],
  });

  factory PexesoConfig.fromJson(Map<String, Object?> j) => PexesoConfig(
    cols: j['cols'] as int? ?? 4,
    rows: j['rows'] as int? ?? 6,
    aiMemory: (j['aiMemory'] as List?)?.cast<int>() ?? const [2, 4, 6, 10, 36],
    aiRecallPct: (j['aiRecallPct'] as List?)?.cast<int>() ?? const [50, 65, 80, 90, 100],
  );

  final int cols, rows;
  final List<int> aiMemory, aiRecallPct;

  int get cards => cols * rows;
}

class PexesoState {
  const PexesoState({
    required this.config,
    required this.cards,
    required this.taken,
    required this.open,
    required this.turn,
    required this.pairsA,
    required this.pairsB,
    required this.run,
    required this.flips,
    required this.seen,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final PexesoConfig config;

  /// Picture id per position, rows from seat B's side.
  final List<int> cards;

  /// Who took each position; null = still on the table.
  final List<Seat?> taken;

  /// Face-up cards not taken: one after a first flip, two after a mismatch.
  final List<int> open;
  final Seat turn;
  final int pairsA, pairsB;

  /// Pairs in a row of the seat to move.
  final int run;
  final int flips;

  /// Every flip in order (public: both players saw it).
  final List<int> seen;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int pairsOf(Seat s) => s == Seat.a ? pairsA : pairsB;
  int get remainingPairs => taken.where((t) => t == null).length ~/ 2;

  /// True when the seat to move has one card open and must flip the second.
  bool get secondFlip => open.length == 1;

  PexesoState copyWith({
    List<Seat?>? taken,
    List<int>? open,
    Seat? turn,
    int? pairsA,
    int? pairsB,
    int? run,
    int? flips,
    List<int>? seen,
    bool? over,
    Seat? winner,
  }) => PexesoState(
    config: config,
    cards: cards,
    taken: taken ?? this.taken,
    open: open ?? this.open,
    turn: turn ?? this.turn,
    pairsA: pairsA ?? this.pairsA,
    pairsB: pairsB ?? this.pairsB,
    run: run ?? this.run,
    flips: flips ?? this.flips,
    seen: seen ?? this.seen,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng,
  );
}

/// `{by: a|b, card}` or `{by: timeout}`.
class PexesoAction {
  const PexesoAction(this.by, this.card);
  const PexesoAction.timeout() : by = null, card = -1;

  final Seat? by;
  final int card;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'card': card};

  @override
  bool operator ==(Object other) => other is PexesoAction && other.by == by && other.card == card;

  @override
  int get hashCode => Object.hash(by, card);
}

class PexesoResult extends TableResult {
  PexesoResult(this.winner, this.scoreA, this.scoreB, this.pairs);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int pairs;

  @override
  int get stars => switch (winner) {
    Seat.a => scoreA * 3 >= pairs * 2 ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'pairs': pairs};
}

class PexesoRules extends TableRules<PexesoState, PexesoAction, PexesoResult> {
  @override
  String get id => 'pexeso';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  PexesoState init(Map<String, Object?> config, int seed) {
    final c = PexesoConfig.fromJson(config);
    if (c.cards.isOdd || c.cards < 4 || c.cards > pexesoPictures * 2) {
      throw ArgumentError('pexeso: ${c.cols}×${c.rows} must be even and at most ${pexesoPictures * 2} cards');
    }
    final r = Prng(seed);
    final pictures = r.shuffle(List<int>.generate(pexesoPictures, (i) => i)).sublist(0, c.cards ~/ 2);
    final deck = r.shuffle([...pictures, ...pictures]);
    return PexesoState(
      config: c,
      cards: List.unmodifiable(deck),
      taken: List.filled(c.cards, null),
      open: const [],
      turn: Seat.a,
      pairsA: 0,
      pairsB: 0,
      run: 0,
      flips: 0,
      seen: const [],
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(PexesoState s) => s.over ? null : s.turn;

  /// Cards the seat may flip now.
  List<int> flippable(PexesoState s) {
    final hidden = s.open.length == 2 ? const <int>[] : s.open;
    return [
      for (var i = 0; i < s.cards.length; i++)
        if (s.taken[i] == null && !hidden.contains(i)) i,
    ];
  }

  @override
  List<PexesoAction> legalActions(PexesoState s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final i in flippable(s)) PexesoAction(seat, i)];

  @override
  PexesoState apply(PexesoState s, PexesoAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _end(s);
    if (a.by != s.turn || a.card < 0 || a.card >= s.cards.length || !flippable(s).contains(a.card)) {
      throw IllegalAction(id, a.toJson());
    }
    final seen = [...s.seen, a.card];
    final flips = s.flips + 1;
    if (!s.secondFlip) {
      return s.copyWith(open: [a.card], seen: seen, flips: flips);
    }
    final first = s.open.single;
    if (s.cards[first] != s.cards[a.card]) {
      return s.copyWith(open: [first, a.card], seen: seen, flips: flips, run: 0, turn: s.turn.other);
    }
    final taken = [...s.taken];
    taken[first] = s.turn;
    taken[a.card] = s.turn;
    final next = s.copyWith(
      taken: taken,
      open: const [],
      seen: seen,
      flips: flips,
      run: s.run + 1,
      pairsA: s.pairsA + (s.turn == Seat.a ? 1 : 0),
      pairsB: s.pairsB + (s.turn == Seat.b ? 1 : 0),
    );
    return next.remainingPairs == 0 ? _end(next) : next;
  }

  PexesoState _end(PexesoState s) {
    final w = s.pairsA == s.pairsB ? null : (s.pairsA > s.pairsB ? Seat.a : Seat.b);
    return PexesoState(
      config: s.config,
      cards: s.cards,
      taken: s.taken,
      open: s.open,
      turn: s.turn,
      pairsA: s.pairsA,
      pairsB: s.pairsB,
      run: s.run,
      flips: s.flips,
      seen: s.seen,
      over: true,
      winner: w,
      rng: s.rng,
    );
  }

  @override
  PexesoResult? result(PexesoState s) =>
      s.over ? PexesoResult(s.winner, s.pairsA, s.pairsB, s.cards.length ~/ 2) : null;

  /// Whether [seat] needs at most one more pair to win for sure.
  static bool _oneFromWin(PexesoState s, Seat seat) {
    final mine = s.pairsOf(seat), theirs = s.pairsOf(seat.other), left = s.remainingPairs;
    return left > 0 && mine + 1 > theirs + left - 1;
  }

  @override
  List<GameEvent> events(PexesoState prev, PexesoAction a, PexesoState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, cells: [a.card], pieces: [next.cards[a.card]]),
    ];
    if (prev.secondFlip) {
      final first = prev.open.single;
      if (next.taken[a.card] != null) {
        out.add(GameEvent(GameEventType.matched, seat: seat, cells: [first, a.card], pieces: [next.cards[a.card]]));
        if (next.run >= 2) out.add(GameEvent(GameEventType.streak, seat: seat, detail: '${next.run}'));
        if (!next.over && _oneFromWin(next, seat) && !_oneFromWin(prev, seat)) {
          out.add(GameEvent(GameEventType.nearWin, seat: seat));
        }
      } else {
        out.add(GameEvent(GameEventType.mismatched, seat: seat, cells: [first, a.card]));
      }
    }
    if (next.over) {
      out.add(_endEvent(next));
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  GameEvent _endEvent(PexesoState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  /// Positions the AI of [level] recalls (still on the table), newest flips first, each with one recall roll.
  Set<int> recall(PexesoState s, int level, Prng ai) {
    final memory = s.config.aiMemory[level - 1];
    final pct = s.config.aiRecallPct[level - 1];
    final out = <int>{};
    final recent = <int>{};
    for (var k = s.seen.length - 1; k >= 0 && recent.length < memory; k--) {
      final p = s.seen[k];
      if (!recent.add(p)) continue;
      if (ai.nextInt(100) < pct && s.taken[p] == null) out.add(p);
    }
    return out;
  }

  @override
  PexesoAction aiAction(PexesoState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final known = recall(s, level, ai);
    final options = flippable(s);
    int pick(List<int> from) => from[ai.nextInt(from.length)];
    if (!s.secondFlip) {
      final byPicture = <int, List<int>>{};
      for (final p in known.toList()..sort()) {
        byPicture.putIfAbsent(s.cards[p], () => []).add(p);
      }
      final pairs = byPicture.values.where((l) => l.length == 2).map((l) => l.first).toList()..sort();
      if (pairs.isNotEmpty) return PexesoAction(seat, pairs.first);
      final unknown = options.where((p) => !known.contains(p)).toList();
      return PexesoAction(seat, pick(unknown.isNotEmpty ? unknown : options));
    }
    final first = s.open.single;
    final match = known.where((p) => p != first && s.cards[p] == s.cards[first]).toList();
    if (match.isNotEmpty) return PexesoAction(seat, match.first);
    final unknown = options.where((p) => !known.contains(p)).toList();
    return PexesoAction(seat, pick(unknown.isNotEmpty ? unknown : options));
  }

  @override
  HintReason explain(PexesoState s, PexesoAction action) {
    if (action.by == null) return HintReason.generic;
    final picture = s.cards[action.card];
    final seenTwice = s.seen.where((p) => s.taken[p] == null && s.cards[p] == picture).toSet().length;
    final pairOpen = s.secondFlip && s.cards[s.open.single] == picture && s.seen.contains(action.card);
    return seenTwice >= 2 || pairOpen ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(PexesoState s, Seat? seat) {
    // Face-down cards are hidden from both seats alike.
    final j = stateToJson(s);
    j['cards'] = [for (var i = 0; i < s.cards.length; i++) s.taken[i] != null || s.open.contains(i) ? s.cards[i] : -1];
    j.remove('rng');
    return j;
  }

  @override
  PexesoAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PexesoAction.timeout();
    return PexesoAction(Seat.fromId(json['by'] as String), json['card'] as int);
  }

  @override
  Map<String, Object?> actionToJson(PexesoAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PexesoState s) => {
    'cols': s.config.cols,
    'rows': s.config.rows,
    'cards': s.cards,
    'taken': [for (final t in s.taken) t?.id ?? ''],
    'open': s.open,
    'turn': s.turn.id,
    'pairs': {'a': s.pairsA, 'b': s.pairsB},
    'run': s.run,
    'flips': s.flips,
    'seen': s.seen,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
