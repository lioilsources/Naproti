import 'package:table_api/table_api.dart';

/// Postřeh, specs/games/postreh.md version 1. Pure Dart: no Flutter here (a test checks it).

/// The deck of a projective plane of prime order [n]: n² + n + 1 cards (lines) of n + 1 symbols (points) each,
/// symbols ascending on a card; any two cards share exactly one symbol (spec "Balíček").
List<List<int>> postrehDeck(int n) {
  if (!const [2, 3, 5, 7].contains(n)) throw ArgumentError.value(n, 'order', 'prime 2, 3, 5 or 7');
  final nn = n * n;
  return [
    for (var m = 0; m < n; m++)
      for (var b = 0; b < n; b++) [for (var x = 0; x < n; x++) x * n + (m * x + b) % n, nn + m],
    for (var c = 0; c < n; c++) [for (var y = 0; y < n; y++) c * n + y, nn + n],
    [for (var m = 0; m <= n; m++) nn + m],
  ];
}

/// The one symbol cards [p] and [q] share.
int commonSymbol(List<int> p, List<int> q) => p.firstWhere(q.contains);

/// How one card looks (spec "Vzhled karty"): symbols in slot order (0 = centre), rotation in degrees and scale in
/// percent per slot, and the turn of the ring.
class PostrehLook {
  const PostrehLook(this.symbols, this.rot, this.scale, this.phase);

  final List<int> symbols, rot, scale;
  final int phase;
}

PostrehLook postrehLook(int look, int card, List<int> symbols, {required int minPct, required int maxPct}) {
  final r = Prng((look ^ ((card + 1) * 0x9E3779B1)) & 0xFFFFFFFF);
  final order = r.shuffle([...symbols]);
  final rot = <int>[], scale = <int>[];
  for (var i = 0; i < order.length; i++) {
    rot.add(r.nextInt(360));
    scale.add(minPct + r.nextInt(maxPct - minPct + 1));
  }
  return PostrehLook(order, rot, scale, r.nextInt(360));
}

class PostrehConfig {
  const PostrehConfig({
    this.order = 5,
    this.freezeTicks = 10,
    this.showTicks = 8,
    this.aiErrorPct = const [30, 20, 12, 6, 2],
    this.starPct = const [40, 15],
    this.streak = 3,
  });

  factory PostrehConfig.fromJson(Map<String, Object?> j) => PostrehConfig(
    order: j['order'] as int? ?? 5,
    freezeTicks: j['freezeTicks'] as int? ?? 10,
    showTicks: j['showTicks'] as int? ?? 8,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [30, 20, 12, 6, 2],
    starPct: (j['starPct'] as List?)?.cast<int>() ?? const [40, 15],
    streak: j['streak'] as int? ?? 3,
  );

  final int order, freezeTicks, showTicks, streak;
  final List<int> aiErrorPct, starPct;

  Map<String, Object?> toJson() => {
    'order': order,
    'freezeTicks': freezeTicks,
    'showTicks': showTicks,
    'aiErrorPct': aiErrorPct,
    'starPct': starPct,
    'streak': streak,
  };
}

class PostrehState {
  const PostrehState({
    required this.config,
    required this.deck,
    required this.middle,
    required this.cardA,
    required this.cardB,
    required this.scoreA,
    required this.scoreB,
    required this.tick,
    required this.frozenA,
    required this.frozenB,
    required this.pause,
    required this.lastSeat,
    required this.lastSymbol,
    required this.streakSeat,
    required this.streakN,
    required this.over,
    required this.look,
    required this.rng,
  });

  final PostrehConfig config;

  /// Cards still to turn up in the middle, in drawing order (hidden from both seats).
  final List<int> deck;

  /// The middle card; -1 after the end.
  final int middle;
  final int cardA, cardB, scoreA, scoreB, tick, frozenA, frozenB, pause;
  final Seat? lastSeat, streakSeat;
  final int lastSymbol, streakN;
  final bool over;
  final int look, rng;

  int get order => config.order;
  int cardOf(Seat s) => s == Seat.a ? cardA : cardB;
  int scoreOf(Seat s) => s == Seat.a ? scoreA : scoreB;
  int frozenOf(Seat s) => s == Seat.a ? frozenA : frozenB;
  bool isFrozen(Seat s) => tick < frozenOf(s);

  /// Middle cards of the whole game (N − 2).
  int get total => order * order + order - 1;

  Map<String, Object?> toJson() => {
    'order': order,
    'deck': deck,
    'middle': middle,
    'cards': {'a': cardA, 'b': cardB},
    'score': {'a': scoreA, 'b': scoreB},
    'tick': tick,
    'frozen': {'a': frozenA, 'b': frozenB},
    'pause': pause,
    'last': {'seat': lastSeat?.id ?? '', 'symbol': lastSymbol},
    'streak': {'seat': streakSeat?.id ?? '', 'n': streakN},
    'over': over,
    'look': look,
    'rng': rng,
  };
}

enum PostrehOp { tap, tick, timeout }

/// `{by: a|b, op: tap, symbol}`, `{by: clock, op: tick, n}` or `{by: timeout}`.
class PostrehAction {
  const PostrehAction.tap(Seat this.by, this.symbol) : op = PostrehOp.tap, n = 0;
  const PostrehAction.tick(this.n) : by = null, op = PostrehOp.tick, symbol = -1;
  const PostrehAction.timeout() : by = null, op = PostrehOp.timeout, symbol = -1, n = 0;

  final Seat? by;
  final PostrehOp op;
  final int symbol, n;

  Map<String, Object?> toJson() => switch (op) {
    PostrehOp.tap => {'by': by!.id, 'op': 'tap', 'symbol': symbol},
    PostrehOp.tick => {'by': 'clock', 'op': 'tick', 'n': n},
    PostrehOp.timeout => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is PostrehAction && other.by == by && other.op == op && other.symbol == symbol && other.n == n;

  @override
  int get hashCode => Object.hash(by, op, symbol, n);

  @override
  String toString() => toJson().toString();
}

class PostrehResult extends TableResult {
  PostrehResult(this.scoreA, this.scoreB, this.total, this.starPct);

  @override
  final int scoreA, scoreB;
  final int total;
  final List<int> starPct;

  @override
  Seat? get winner => scoreA == scoreB ? null : (scoreA > scoreB ? Seat.a : Seat.b);

  @override
  int get stars {
    final d = scoreA - scoreB;
    if (d < 0) return 0;
    if (d == 0) return 1;
    return d * 100 >= starPct[0] * total ? 3 : (d * 100 >= starPct[1] * total ? 2 : 1);
  }

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'total': total};
}

class PostrehRules extends TableRules<PostrehState, PostrehAction, PostrehResult> {
  @override
  String get id => 'postreh';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  final Map<int, List<List<int>>> _decks = {};

  /// The cards of order [n], built once.
  List<List<int>> deckOf(int n) => _decks.putIfAbsent(n, () => postrehDeck(n));

  /// The symbols of [card] in a game of [s].
  List<int> symbolsOf(PostrehState s, int card) => deckOf(s.order)[card];

  /// The symbol [seat]'s card shares with the middle card.
  int answer(PostrehState s, Seat seat) => commonSymbol(symbolsOf(s, s.cardOf(seat)), symbolsOf(s, s.middle));

  @override
  PostrehState init(Map<String, Object?> config, int seed) {
    final c = PostrehConfig.fromJson(config);
    final cards = deckOf(c.order);
    final r = Prng(seed);
    final deck = r.shuffle([for (var i = 0; i < cards.length; i++) i]);
    final look = r.nextU32();
    return PostrehState(
      config: c,
      deck: List.unmodifiable(deck.sublist(3)),
      middle: deck[0],
      cardA: deck[1],
      cardB: deck[2],
      scoreA: 0,
      scoreB: 0,
      tick: 0,
      frozenA: 0,
      frozenB: 0,
      pause: 0,
      lastSeat: null,
      lastSymbol: -1,
      streakSeat: null,
      streakN: 0,
      over: false,
      look: look,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(PostrehState s) => null;

  /// True when [seat] may tap now.
  bool canTap(PostrehState s, Seat seat) => !s.over && s.pause == 0 && !s.isFrozen(seat);

  @override
  List<PostrehAction> legalActions(PostrehState s, Seat seat) =>
      canTap(s, seat) ? [for (final sym in symbolsOf(s, s.cardOf(seat))) PostrehAction.tap(seat, sym)] : const [];

  @override
  PostrehState apply(PostrehState s, PostrehAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case PostrehOp.timeout:
        return _copy(s, over: true);
      case PostrehOp.tick:
        if (a.n < 1) throw IllegalAction(id, a.toJson());
        return _copy(s, tick: s.tick + a.n, pause: s.pause > a.n ? s.pause - a.n : 0);
      case PostrehOp.tap:
        final seat = a.by!;
        if (!canTap(s, seat) || !symbolsOf(s, s.cardOf(seat)).contains(a.symbol)) {
          throw IllegalAction(id, a.toJson());
        }
        if (a.symbol != answer(s, seat)) {
          final until = s.tick + s.config.freezeTicks;
          return _copy(s, frozenA: seat == Seat.a ? until : null, frozenB: seat == Seat.b ? until : null);
        }
        final end = s.deck.isEmpty;
        return _copy(
          s,
          deck: end ? s.deck : List.unmodifiable(s.deck.sublist(1)),
          middle: end ? -1 : s.deck.first,
          cardA: seat == Seat.a ? s.middle : null,
          cardB: seat == Seat.b ? s.middle : null,
          scoreA: seat == Seat.a ? s.scoreA + 1 : null,
          scoreB: seat == Seat.b ? s.scoreB + 1 : null,
          pause: end ? 0 : s.config.showTicks,
          last: (seat, a.symbol),
          streak: (seat, s.streakSeat == seat ? s.streakN + 1 : 1),
          over: end,
        );
    }
  }

  PostrehState _copy(
    PostrehState s, {
    List<int>? deck,
    int? middle,
    int? cardA,
    int? cardB,
    int? scoreA,
    int? scoreB,
    int? tick,
    int? frozenA,
    int? frozenB,
    int? pause,
    (Seat, int)? last,
    (Seat, int)? streak,
    bool? over,
  }) => PostrehState(
    config: s.config,
    deck: deck ?? s.deck,
    middle: middle ?? s.middle,
    cardA: cardA ?? s.cardA,
    cardB: cardB ?? s.cardB,
    scoreA: scoreA ?? s.scoreA,
    scoreB: scoreB ?? s.scoreB,
    tick: tick ?? s.tick,
    frozenA: frozenA ?? s.frozenA,
    frozenB: frozenB ?? s.frozenB,
    pause: pause ?? s.pause,
    lastSeat: last?.$1 ?? s.lastSeat,
    lastSymbol: last?.$2 ?? s.lastSymbol,
    streakSeat: streak?.$1 ?? s.streakSeat,
    streakN: streak?.$2 ?? s.streakN,
    over: over ?? s.over,
    look: s.look,
    rng: s.rng,
  );

  @override
  PostrehAction aiAction(PostrehState s, Seat seat, int level, Prng ai) {
    if (!canTap(s, seat)) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final right = answer(s, seat);
    if (ai.nextInt(100) < s.config.aiErrorPct[level - 1]) {
      final others = [
        for (final sym in symbolsOf(s, s.cardOf(seat)))
          if (sym != right) sym,
      ];
      return PostrehAction.tap(seat, others[ai.nextInt(others.length)]);
    }
    return PostrehAction.tap(seat, right);
  }

  @override
  PostrehResult? result(PostrehState s) => s.over ? PostrehResult(s.scoreA, s.scoreB, s.total, s.config.starPct) : null;

  @override
  List<GameEvent> events(PostrehState prev, PostrehAction a, PostrehState next) {
    final out = <GameEvent>[];
    if (a.op == PostrehOp.tap) {
      final seat = a.by!;
      if (next.scoreOf(seat) > prev.scoreOf(seat)) {
        out.add(GameEvent(GameEventType.matched, seat: seat, pieces: [prev.middle], cells: [a.symbol]));
        if (next.streakN == next.config.streak) {
          out.add(GameEvent(GameEventType.streak, seat: seat, detail: '${next.streakN}'));
        }
        if (!next.over && next.deck.isEmpty && next.scoreA != next.scoreB) {
          out.add(GameEvent(GameEventType.nearWin, seat: next.scoreA > next.scoreB ? Seat.a : Seat.b));
        }
      } else {
        out.add(GameEvent(GameEventType.mismatched, seat: seat, cells: [a.symbol]));
      }
    }
    if (next.over) {
      final w = result(next)!.winner;
      out.add(w == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: w));
    }
    return out;
  }

  /// Public view: the deck order and the rng stay hidden; `left` counts the deck.
  @override
  Map<String, Object?> view(PostrehState s, Seat? seat) => {
    ...s.toJson()
      ..remove('deck')
      ..remove('rng'),
    'left': s.deck.length,
  };

  @override
  HintReason explain(PostrehState s, PostrehAction action) {
    if (action.op != PostrehOp.tap) return HintReason.generic;
    return action.symbol == answer(s, action.by!) ? HintReason.score : HintReason.risk;
  }

  @override
  PostrehAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const PostrehAction.timeout(),
    'clock' => PostrehAction.tick(json['n'] as int),
    final by => PostrehAction.tap(Seat.fromId(by as String), json['symbol'] as int),
  };

  @override
  Map<String, Object?> actionToJson(PostrehAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PostrehState s) => s.toJson();
}
