import 'package:table_api/table_api.dart';

/// Černý Petr, specs/games/petr.md version 1. Pure Dart: no Flutter here (a test checks it).

/// Picture ids 0–17 as in pexeso (`tilePicture`); 8 is Black Peter and never comes in pairs.
const petrPictures = 18;
const petrPeter = 8;

class PetrConfig {
  const PetrConfig({this.pairs = 12, this.aiAvoidPct = const [0, 0, 60, 85, 100], this.aiShuffleLevel = 2});

  factory PetrConfig.fromJson(Map<String, Object?> j) => PetrConfig(
    pairs: j['pairs'] as int? ?? 12,
    aiAvoidPct: (j['aiAvoidPct'] as List?)?.cast<int>() ?? const [0, 0, 60, 85, 100],
    aiShuffleLevel: j['aiShuffleLevel'] as int? ?? 2,
  );

  final int pairs;
  final List<int> aiAvoidPct;
  final int aiShuffleLevel;
}

class PetrState {
  const PetrState({
    required this.config,
    required this.handA,
    required this.handB,
    required this.discardsA,
    required this.discardsB,
    required this.turn,
    required this.draws,
    required this.shuffledA,
    required this.shuffledB,
    required this.knows,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final PetrConfig config;

  /// Each hand in its owner's order (index 0 on the owner's left).
  final List<int> handA, handB;

  /// Discarded pairs (picture ids) in order.
  final List<int> discardsA, discardsB;
  final Seat turn;
  final int draws;
  final bool shuffledA, shuffledB;

  /// The seat that knows where Peter is in the other hand (it gave Peter away; no shuffle since).
  final Seat? knows;
  final bool over;

  /// Null while running or after a draw (timeout).
  final Seat? winner;
  final int rng;

  List<int> hand(Seat s) => s == Seat.a ? handA : handB;
  List<int> discards(Seat s) => s == Seat.a ? discardsA : discardsB;
  bool shuffled(Seat s) => s == Seat.a ? shuffledA : shuffledB;

  /// The seat being drawn from.
  Seat get holder => turn.other;

  PetrState copyWith({
    List<int>? handA,
    List<int>? handB,
    List<int>? discardsA,
    List<int>? discardsB,
    Seat? turn,
    int? draws,
    bool? shuffledA,
    bool? shuffledB,
    Seat? Function()? knows,
    bool? over,
    Seat? winner,
    int? rng,
  }) => PetrState(
    config: config,
    handA: handA ?? this.handA,
    handB: handB ?? this.handB,
    discardsA: discardsA ?? this.discardsA,
    discardsB: discardsB ?? this.discardsB,
    turn: turn ?? this.turn,
    draws: draws ?? this.draws,
    shuffledA: shuffledA ?? this.shuffledA,
    shuffledB: shuffledB ?? this.shuffledB,
    knows: knows == null ? this.knows : knows(),
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

enum PetrOp { draw, shuffle, timeout }

/// `{by, op: draw, card}`, `{by, op: shuffle}` or `{by: timeout}`.
class PetrAction {
  const PetrAction.draw(Seat this.by, this.card) : op = PetrOp.draw;
  const PetrAction.shuffle(Seat this.by) : op = PetrOp.shuffle, card = -1;
  const PetrAction.timeout() : by = null, op = PetrOp.timeout, card = -1;

  final Seat? by;
  final PetrOp op;
  final int card;

  Map<String, Object?> toJson() => switch (op) {
    PetrOp.draw => {'by': by!.id, 'op': 'draw', 'card': card},
    PetrOp.shuffle => {'by': by!.id, 'op': 'shuffle'},
    PetrOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) => other is PetrAction && other.by == by && other.op == op && other.card == card;

  @override
  int get hashCode => Object.hash(by, op, card);
}

class PetrResult extends TableResult {
  PetrResult(this.winner, this.pairsA, this.pairsB, this.draws);

  @override
  final Seat? winner;
  final int pairsA, pairsB, draws;

  @override
  int get scoreA => winner == Seat.a ? 1 : 0;
  @override
  int get scoreB => winner == Seat.b ? 1 : 0;

  @override
  int get stars => switch (winner) {
    Seat.a => 3,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {
    ...baseJson(),
    'pairs': {'a': pairsA, 'b': pairsB},
    'draws': draws,
  };
}

class PetrRules extends TableRules<PetrState, PetrAction, PetrResult> {
  @override
  String get id => 'petr';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  /// Removes every pair from [hand] (spec: Průběh 2); returns the discarded pictures in order.
  static List<int> discardPairs(List<int> hand) {
    final out = <int>[];
    var i = 0;
    while (i < hand.length) {
      final j = hand[i] == petrPeter ? -1 : hand.indexOf(hand[i], i + 1);
      if (j < 0) {
        i++;
        continue;
      }
      out.add(hand[i]);
      hand
        ..removeAt(j)
        ..removeAt(i);
    }
    return out;
  }

  @override
  PetrState init(Map<String, Object?> config, int seed) {
    final c = PetrConfig.fromJson(config);
    if (c.pairs < 2 || c.pairs >= petrPictures) throw ArgumentError('petr: pairs ${c.pairs} must be 2–17');
    final r = Prng(seed);
    final pool = r
        .shuffle([
          for (var i = 0; i < petrPictures; i++)
            if (i != petrPeter) i,
        ])
        .sublist(0, c.pairs);
    final deck = r.shuffle([...pool, ...pool, petrPeter]);
    final a = [for (var k = 1; k < deck.length; k += 2) deck[k]];
    final b = [for (var k = 0; k < deck.length; k += 2) deck[k]];
    final da = discardPairs(a), db = discardPairs(b);
    final s = PetrState(
      config: c,
      handA: List.unmodifiable(a),
      handB: List.unmodifiable(b),
      discardsA: List.unmodifiable(da),
      discardsB: List.unmodifiable(db),
      turn: Seat.a,
      draws: 0,
      shuffledA: false,
      shuffledB: false,
      knows: null,
      over: false,
      winner: null,
      rng: r.state,
    );
    return _endIfEmpty(s);
  }

  PetrState _endIfEmpty(PetrState s) {
    if (s.handA.isNotEmpty && s.handB.isNotEmpty) return s;
    return s.copyWith(over: true, winner: s.handA.contains(petrPeter) ? Seat.b : Seat.a);
  }

  @override
  Seat? toMove(PetrState s) => s.over ? null : s.turn;

  bool canShuffle(PetrState s, Seat seat) => !s.over && !s.shuffled(seat) && s.hand(seat).length >= 2;

  @override
  List<PetrAction> legalActions(PetrState s, Seat seat) => [
    if (!s.over && seat == s.turn)
      for (var i = 0; i < s.hand(s.holder).length; i++) PetrAction.draw(seat, i),
    if (canShuffle(s, seat)) PetrAction.shuffle(seat),
  ];

  @override
  PetrState apply(PetrState s, PetrAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case PetrOp.timeout:
        return s.copyWith(over: true);
      case PetrOp.shuffle:
        final seat = a.by!;
        if (!canShuffle(s, seat)) throw IllegalAction(id, a.toJson());
        final r = Prng(s.rng);
        final hand = r.shuffle([...s.hand(seat)]);
        final h = List<int>.unmodifiable(hand);
        return s.copyWith(
          handA: seat == Seat.a ? h : null,
          handB: seat == Seat.b ? h : null,
          shuffledA: seat == Seat.a ? true : null,
          shuffledB: seat == Seat.b ? true : null,
          knows: s.knows == seat.other ? () => null : null,
          rng: r.state,
        );
      case PetrOp.draw:
        final seat = a.by!;
        final from = s.hand(s.holder);
        if (seat != s.turn || a.card < 0 || a.card >= from.length) throw IllegalAction(id, a.toJson());
        final card = from[a.card];
        final giver = [...from]..removeAt(a.card);
        final mine = [...s.hand(seat), card];
        final discarded = [...s.discards(seat), ...discardPairs(mine)];
        final next = s.copyWith(
          handA: List.unmodifiable(seat == Seat.a ? mine : giver),
          handB: List.unmodifiable(seat == Seat.b ? mine : giver),
          discardsA: seat == Seat.a ? List.unmodifiable(discarded) : null,
          discardsB: seat == Seat.b ? List.unmodifiable(discarded) : null,
          turn: s.holder,
          draws: s.draws + 1,
          shuffledA: false,
          shuffledB: false,
          knows: card == petrPeter ? () => s.holder : null,
        );
        return _endIfEmpty(next);
    }
  }

  @override
  PetrResult? result(PetrState s) =>
      s.over ? PetrResult(s.winner, s.discardsA.length, s.discardsB.length, s.draws) : null;

  @override
  List<GameEvent> events(PetrState prev, PetrAction a, PetrState next) {
    final out = <GameEvent>[];
    switch (a.op) {
      case PetrOp.timeout:
        break;
      case PetrOp.shuffle:
        out.add(GameEvent(GameEventType.moved, seat: a.by, detail: 'shuffle'));
      case PetrOp.draw:
        final seat = a.by!;
        out.add(GameEvent(GameEventType.moved, seat: seat, cells: [a.card]));
        if (prev.hand(prev.holder)[a.card] == petrPeter) {
          out.add(GameEvent(GameEventType.missed, seat: seat, detail: 'peter'));
        }
        final d = next.discards(seat);
        if (d.length > prev.discards(seat).length) {
          out.add(GameEvent(GameEventType.matched, seat: seat, pieces: [d.last]));
        }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    } else if (a.op == PetrOp.draw) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Whether the AI of [seat] (not to move) reshuffles now: the opponent knows where its Peter is.
  bool aiWantsShuffle(PetrState s, Seat seat, int level) {
    if (s.over || seat == s.turn || !canShuffle(s, seat)) return false;
    final v = view(s, seat);
    return level >= s.config.aiShuffleLevel && v['knows'] == seat.other.id;
  }

  @override
  PetrAction aiAction(PetrState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (seat != s.turn) {
      if (!canShuffle(s, seat)) throw IllegalAction(id, {'by': seat.id, 'level': level});
      return PetrAction.shuffle(seat);
    }
    // Only what the seat may see: the opponent's card count and a Peter it gave away itself.
    final v = view(s, seat);
    final n = ((v['hands'] as Map)[seat.other.id] as List).length;
    final known = v['peterAt'] as int;
    if (known >= 0 && n > 1 && ai.nextInt(100) < s.config.aiAvoidPct[level - 1]) {
      final k = ai.nextInt(n - 1);
      return PetrAction.draw(seat, k >= known ? k + 1 : k);
    }
    return PetrAction.draw(seat, ai.nextInt(n));
  }

  @override
  HintReason explain(PetrState s, PetrAction action) {
    if (action.op != PetrOp.draw) return HintReason.generic;
    final known = view(s, action.by)['peterAt'] as int;
    if (known < 0) return HintReason.generic;
    return action.card == known ? HintReason.risk : HintReason.safe;
  }

  @override
  Map<String, Object?> view(PetrState s, Seat? seat) {
    final j = stateToJson(s);
    j.remove('rng');
    j['hands'] = {for (final x in Seat.values) x.id: x == seat ? s.hand(x) : List.filled(s.hand(x).length, -1)};
    j['peterAt'] = seat != null && s.knows == seat ? s.hand(seat.other).indexOf(petrPeter) : -1;
    return j;
  }

  @override
  PetrAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PetrAction.timeout();
    final by = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'draw' => PetrAction.draw(by, json['card'] as int),
      'shuffle' => PetrAction.shuffle(by),
      final op => throw FormatException('petr: unknown op $op'),
    };
  }

  @override
  Map<String, Object?> actionToJson(PetrAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PetrState s) => {
    'pairs': s.config.pairs,
    'hands': {'a': s.handA, 'b': s.handB},
    'discards': {'a': s.discardsA, 'b': s.discardsB},
    'turn': s.turn.id,
    'draws': s.draws,
    'shuffled': {'a': s.shuffledA, 'b': s.shuffledB},
    'knows': s.knows?.id ?? '',
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
