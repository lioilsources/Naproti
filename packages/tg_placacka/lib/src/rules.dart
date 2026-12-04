import 'package:table_api/table_api.dart';

/// Plácačka, specs/games/placacka.md version 1. Pure Dart: no Flutter here (a test checks it).

/// Most different pictures a deck can have (Sloty).
const placackaMaxPictures = 10;

class PlacackaConfig {
  const PlacackaConfig({this.pictures = 8, this.copies = 4, this.aiFalsePct = const [15, 10, 6, 3, 0]});

  factory PlacackaConfig.fromJson(Map<String, Object?> j) => PlacackaConfig(
    pictures: j['pictures'] as int? ?? 8,
    copies: j['copies'] as int? ?? 4,
    aiFalsePct: (j['aiFalsePct'] as List?)?.cast<int>() ?? const [15, 10, 6, 3, 0],
  );

  final int pictures, copies;
  final List<int> aiFalsePct;

  int get cards => pictures * copies;
}

class PlacackaState {
  const PlacackaState({
    required this.config,
    required this.stackA,
    required this.stackB,
    required this.pile,
    required this.pileBy,
    required this.turn,
    required this.takesA,
    required this.takesB,
    required this.falsesA,
    required this.falsesB,
    required this.flips,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final PlacackaConfig config;

  /// Face-down stacks, index 0 = top (flipped next).
  final List<int> stackA, stackB;

  /// The shared face-up pile, last = top; [pileBy] says who flipped each card.
  final List<int> pile;
  final List<Seat> pileBy;

  /// The seat that flips next.
  final Seat turn;
  final int takesA, takesB, falsesA, falsesB, flips;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  List<int> stackOf(Seat s) => s == Seat.a ? stackA : stackB;
  int takesOf(Seat s) => s == Seat.a ? takesA : takesB;
  int falsesOf(Seat s) => s == Seat.a ? falsesA : falsesB;

  /// The two top cards of the pile show the same picture.
  bool get match => pile.length >= 2 && pile[pile.length - 1] == pile[pile.length - 2];

  PlacackaState copyWith({
    List<int>? stackA,
    List<int>? stackB,
    List<int>? pile,
    List<Seat>? pileBy,
    Seat? turn,
    int? takesA,
    int? takesB,
    int? falsesA,
    int? falsesB,
    int? flips,
    bool? over,
    Seat? winner,
  }) => PlacackaState(
    config: config,
    stackA: stackA ?? this.stackA,
    stackB: stackB ?? this.stackB,
    pile: pile ?? this.pile,
    pileBy: pileBy ?? this.pileBy,
    turn: turn ?? this.turn,
    takesA: takesA ?? this.takesA,
    takesB: takesB ?? this.takesB,
    falsesA: falsesA ?? this.falsesA,
    falsesB: falsesB ?? this.falsesB,
    flips: flips ?? this.flips,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng,
  );

  /// The same state with [s]'s stack replaced.
  PlacackaState withStack(Seat s, List<int> stack) => s == Seat.a ? copyWith(stackA: stack) : copyWith(stackB: stack);
}

enum PlacackaOp { flip, slap, timeout }

/// `{by: a|b, op: flip|slap}` or `{by: timeout}`.
class PlacackaAction {
  const PlacackaAction.flip(Seat this.by) : op = PlacackaOp.flip;
  const PlacackaAction.slap(Seat this.by) : op = PlacackaOp.slap;
  const PlacackaAction.timeout() : by = null, op = PlacackaOp.timeout;

  final Seat? by;
  final PlacackaOp op;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': op.name};

  @override
  bool operator ==(Object other) => other is PlacackaAction && other.by == by && other.op == op;

  @override
  int get hashCode => Object.hash(by, op);

  @override
  String toString() => toJson().toString();
}

class PlacackaResult extends TableResult {
  PlacackaResult(this.winner, this.scoreA, this.scoreB, this.cards, this.falsesA);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int cards, falsesA;

  @override
  int get stars => switch (winner) {
    Seat.a => falsesA == 0 ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'cards': cards};
}

class PlacackaRules extends TableRules<PlacackaState, PlacackaAction, PlacackaResult> {
  @override
  String get id => 'placacka';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  PlacackaState init(Map<String, Object?> config, int seed) {
    final c = PlacackaConfig.fromJson(config);
    if (c.pictures < 2 || c.pictures > placackaMaxPictures || c.copies < 2 || c.cards.isOdd) {
      throw ArgumentError('placacka: ${c.pictures} pictures × ${c.copies} copies');
    }
    final r = Prng(seed);
    final deck = r.shuffle([
      for (var p = 0; p < c.pictures; p++)
        for (var k = 0; k < c.copies; k++) p,
    ]);
    return PlacackaState(
      config: c,
      stackA: List.unmodifiable([for (var i = 0; i < deck.length; i += 2) deck[i]]),
      stackB: List.unmodifiable([for (var i = 1; i < deck.length; i += 2) deck[i]]),
      pile: const [],
      pileBy: const [],
      turn: Seat.a,
      takesA: 0,
      takesB: 0,
      falsesA: 0,
      falsesB: 0,
      flips: 0,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  /// Simultaneous: nobody in particular is to move (specs/README.md); [PlacackaState.turn] only says who flips.
  @override
  Seat? toMove(PlacackaState s) => null;

  @override
  List<PlacackaAction> legalActions(PlacackaState s, Seat seat) => s.over
      ? const []
      : [if (s.turn == seat) PlacackaAction.flip(seat), if (s.pile.isNotEmpty) PlacackaAction.slap(seat)];

  @override
  PlacackaState apply(PlacackaState s, PlacackaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    final by = a.by;
    if (by == null) return _end(s, _byCards(s));
    if (!legalActions(s, by).contains(a)) throw IllegalAction(id, a.toJson());
    final mine = s.stackOf(by), theirs = s.stackOf(by.other);
    if (a.op == PlacackaOp.flip) {
      if (mine.isEmpty) return _end(s, by.other); // out of cards on its turn (spec Průběh 5)
      return s
          .withStack(by, List.unmodifiable(mine.sublist(1)))
          .copyWith(
            pile: List.unmodifiable([...s.pile, mine.first]),
            pileBy: List.unmodifiable([...s.pileBy, by]),
            turn: by.other,
            flips: s.flips + 1,
          );
    }
    if (s.match) {
      final next = s
          .withStack(by, List.unmodifiable([...mine, ...s.pile]))
          .copyWith(
            pile: const [],
            pileBy: const [],
            takesA: s.takesA + (by == Seat.a ? 1 : 0),
            takesB: s.takesB + (by == Seat.b ? 1 : 0),
          );
      return theirs.isEmpty ? _end(next, by) : next;
    }
    final counted = s.copyWith(
      falsesA: s.falsesA + (by == Seat.a ? 1 : 0),
      falsesB: s.falsesB + (by == Seat.b ? 1 : 0),
    );
    if (mine.isEmpty) return counted;
    return counted
        .withStack(by, List.unmodifiable(mine.sublist(1)))
        .withStack(by.other, List.unmodifiable([...theirs, mine.first]));
  }

  /// More face-down cards wins; null = draw.
  static Seat? _byCards(PlacackaState s) =>
      s.stackA.length == s.stackB.length ? null : (s.stackA.length > s.stackB.length ? Seat.a : Seat.b);

  PlacackaState _end(PlacackaState s, Seat? winner) => PlacackaState(
    config: s.config,
    stackA: s.stackA,
    stackB: s.stackB,
    pile: s.pile,
    pileBy: s.pileBy,
    turn: s.turn,
    takesA: s.takesA,
    takesB: s.takesB,
    falsesA: s.falsesA,
    falsesB: s.falsesB,
    flips: s.flips,
    over: true,
    winner: winner,
    rng: s.rng,
  );

  @override
  PlacackaResult? result(PlacackaState s) =>
      s.over ? PlacackaResult(s.winner, s.stackA.length, s.stackB.length, s.config.cards, s.falsesA) : null;

  @override
  List<GameEvent> events(PlacackaState prev, PlacackaAction a, PlacackaState next) {
    final by = a.by;
    final out = <GameEvent>[];
    if (by != null && a.op == PlacackaOp.flip && next.pile.length > prev.pile.length) {
      out.add(GameEvent(GameEventType.moved, seat: by, pieces: [next.pile.last]));
    } else if (by != null && a.op == PlacackaOp.slap) {
      if (prev.match) {
        out.add(GameEvent(GameEventType.matched, seat: by, pieces: [prev.pile.last], detail: '${prev.pile.length}'));
      } else {
        final mine = prev.stackOf(by);
        out.add(GameEvent(GameEventType.mismatched, seat: by, pieces: [if (mine.isNotEmpty) mine.first]));
      }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    }
    return out;
  }

  @override
  PlacackaAction aiAction(PlacackaState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (s.match) return PlacackaAction.slap(seat);
    if (s.turn != seat) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (s.pile.isNotEmpty && ai.nextInt(100) < s.config.aiFalsePct[level - 1]) return PlacackaAction.slap(seat);
    return PlacackaAction.flip(seat);
  }

  @override
  HintReason explain(PlacackaState s, PlacackaAction action) =>
      action.op == PlacackaOp.slap && s.match ? HintReason.score : HintReason.generic;

  @override
  Map<String, Object?> view(PlacackaState s, Seat? seat) {
    // Face-down stacks are hidden from both seats alike: only their sizes.
    final j = stateToJson(s);
    j['stacks'] = {'a': s.stackA.length, 'b': s.stackB.length};
    j.remove('rng');
    return j;
  }

  @override
  PlacackaAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PlacackaAction.timeout();
    final by = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'flip' => PlacackaAction.flip(by),
      'slap' => PlacackaAction.slap(by),
      _ => throw FormatException('placacka: unknown op ${json['op']}'),
    };
  }

  @override
  Map<String, Object?> actionToJson(PlacackaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PlacackaState s) => {
    'pictures': s.config.pictures,
    'copies': s.config.copies,
    'stacks': {'a': s.stackA, 'b': s.stackB},
    'pile': s.pile,
    'pileBy': [for (final p in s.pileBy) p.id],
    'turn': s.turn.id,
    'takes': {'a': s.takesA, 'b': s.takesB},
    'falses': {'a': s.falsesA, 'b': s.falsesB},
    'flips': s.flips,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
