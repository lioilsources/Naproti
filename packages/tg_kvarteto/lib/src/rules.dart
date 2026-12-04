import 'package:table_api/table_api.dart';

import 'knowledge.dart';

/// Kvarteto, specs/games/kvarteto.md version 1. Pure Dart: no Flutter here (a test checks it).

/// Quartet of card [c] (card = 4 × quartet + member).
int quartetOf(int c) => c ~/ 4;

/// Member 0–3 of card [c].
int memberOf(int c) => c % 4;

class KvartetoConfig {
  const KvartetoConfig({
    this.quartets = 8,
    this.hand = 7,
    this.aiErrorPct = const [50, 30, 15, 5, 0],
    this.aiMemory = const [0, 0, 6, 10, 12],
    this.star3Margin = 2,
  });

  factory KvartetoConfig.fromJson(Map<String, Object?> j) => KvartetoConfig(
    quartets: j['quartets'] as int? ?? 8,
    hand: j['hand'] as int? ?? 7,
    aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? const [50, 30, 15, 5, 0],
    aiMemory: (j['aiMemory'] as List?)?.cast<int>() ?? const [0, 0, 6, 10, 12],
    star3Margin: j['star3Margin'] as int? ?? 2,
  );

  final int quartets, hand, star3Margin;
  final List<int> aiErrorPct, aiMemory;

  int get cards => quartets * 4;
}

/// One public ask: [by] asked for [card]; [got] = the other seat had it.
typedef KvartetoAsk = ({Seat by, int card, bool got});

class KvartetoState {
  const KvartetoState({
    required this.config,
    required this.handA,
    required this.handB,
    required this.stock,
    required this.laidA,
    required this.laidB,
    required this.turn,
    required this.run,
    required this.asks,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final KvartetoConfig config;

  /// Sorted ascending.
  final List<int> handA, handB;

  /// Face down; the top card is the last one.
  final List<int> stock;

  /// Quartets laid down, in order.
  final List<int> laidA, laidB;
  final Seat turn;

  /// Successful asks in a row of the seat to move.
  final int run;

  /// Every ask in order (public: both players heard it).
  final List<KvartetoAsk> asks;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  List<int> handOf(Seat s) => s == Seat.a ? handA : handB;
  List<int> laidOf(Seat s) => s == Seat.a ? laidA : laidB;
  int get laidCount => laidA.length + laidB.length;
}

/// `{by: a|b, card}` or `{by: timeout}`.
class KvartetoAction {
  const KvartetoAction(this.by, this.card);
  const KvartetoAction.timeout() : by = null, card = -1;

  final Seat? by;
  final int card;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'card': card};

  @override
  bool operator ==(Object other) => other is KvartetoAction && other.by == by && other.card == card;

  @override
  int get hashCode => Object.hash(by, card);
}

class KvartetoResult extends TableResult {
  KvartetoResult(this.winner, this.scoreA, this.scoreB, this.quartets, this.margin3);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int quartets, margin3;

  @override
  int get stars => switch (winner) {
    Seat.a => scoreA - scoreB >= margin3 ? 3 : 2,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'quartets': quartets};
}

/// A mutable working copy used inside [KvartetoRules.apply] and [KvartetoRules.init].
class _Work {
  _Work(KvartetoState s)
    : config = s.config,
      hands = {
        Seat.a: [...s.handA],
        Seat.b: [...s.handB],
      },
      laid = {
        Seat.a: [...s.laidA],
        Seat.b: [...s.laidB],
      },
      stock = [...s.stock],
      turn = s.turn,
      run = s.run,
      asks = [...s.asks],
      rng = s.rng;

  final KvartetoConfig config;
  final Map<Seat, List<int>> hands, laid;
  final List<int> stock;
  final List<KvartetoAsk> asks;
  Seat turn;
  int run, rng;

  void give(Seat s, int c) => hands[s]!
    ..add(c)
    ..sort();

  /// Lays down every complete quartet in [s]'s hand, ascending.
  void lay(Seat s) {
    final h = hands[s]!;
    for (var q = 0; q < config.quartets; q++) {
      if (h.where((c) => quartetOf(c) == q).length == 4) {
        h.removeWhere((c) => quartetOf(c) == q);
        laid[s]!.add(q);
      }
    }
  }

  /// Lays down ([first] before the other seat), then refills an empty hand of the seat to move (Průběh 4).
  /// Returns true when every quartet is laid down.
  bool settle(Seat first) {
    lay(first);
    lay(first.other);
    while (laid[Seat.a]!.length + laid[Seat.b]!.length < config.quartets) {
      if (hands[turn]!.isNotEmpty) return false;
      if (stock.isNotEmpty) {
        give(turn, stock.removeLast());
        lay(turn);
      } else {
        turn = turn.other;
      }
    }
    return true;
  }

  KvartetoState freeze({required bool over}) => KvartetoState(
    config: config,
    handA: List.unmodifiable(hands[Seat.a]!),
    handB: List.unmodifiable(hands[Seat.b]!),
    stock: List.unmodifiable(stock),
    laidA: List.unmodifiable(laid[Seat.a]!),
    laidB: List.unmodifiable(laid[Seat.b]!),
    turn: turn,
    run: run,
    asks: List.unmodifiable(asks),
    over: over,
    winner: over ? _winner(laid[Seat.a]!.length, laid[Seat.b]!.length) : null,
    rng: rng,
  );
}

Seat? _winner(int a, int b) => a == b ? null : (a > b ? Seat.a : Seat.b);

class KvartetoRules extends TableRules<KvartetoState, KvartetoAction, KvartetoResult> {
  @override
  String get id => 'kvarteto';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  KvartetoState init(Map<String, Object?> config, int seed) {
    final c = KvartetoConfig.fromJson(config);
    if (c.quartets < 2 || c.quartets > 8 || c.hand < 1 || c.hand * 2 >= c.cards) {
      throw ArgumentError('kvarteto: ${c.quartets} quartets and hand ${c.hand} do not fit');
    }
    final r = Prng(seed);
    final deck = r.shuffle(List<int>.generate(c.cards, (i) => i));
    final a = <int>[], b = <int>[];
    for (var i = 0; i < c.hand * 2; i++) {
      (i.isEven ? a : b).add(deck[i]);
    }
    final empty = KvartetoState(
      config: c,
      handA: a..sort(),
      handB: b..sort(),
      stock: deck.sublist(c.hand * 2),
      laidA: const [],
      laidB: const [],
      turn: Seat.a,
      run: 0,
      asks: const [],
      over: false,
      winner: null,
      rng: r.state,
    );
    final w = _Work(empty);
    return w.freeze(over: w.settle(Seat.a));
  }

  @override
  Seat? toMove(KvartetoState s) => s.over ? null : s.turn;

  /// Whether [seat] may ask for card [c] now (Akce).
  bool canAsk(KvartetoState s, Seat seat, int c) {
    if (s.over || seat != s.turn || c < 0 || c >= s.config.cards) return false;
    final hand = s.handOf(seat);
    return !hand.contains(c) && hand.any((h) => quartetOf(h) == quartetOf(c));
  }

  @override
  List<KvartetoAction> legalActions(KvartetoState s, Seat seat) => [
    for (var c = 0; c < s.config.cards; c++)
      if (canAsk(s, seat, c)) KvartetoAction(seat, c),
  ];

  @override
  KvartetoState apply(KvartetoState s, KvartetoAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _Work(s).freeze(over: true);
    final by = a.by!;
    if (!canAsk(s, by, a.card)) throw IllegalAction(id, a.toJson());
    final w = _Work(s);
    final other = w.hands[by.other]!;
    final got = other.remove(a.card);
    w.asks.add((by: by, card: a.card, got: got));
    if (got) {
      w.give(by, a.card);
      w.run++;
    } else {
      w.run = 0;
      if (w.stock.isNotEmpty) w.give(by, w.stock.removeLast());
      w.turn = by.other;
    }
    return w.freeze(over: w.settle(by));
  }

  @override
  KvartetoResult? result(KvartetoState s) =>
      s.over ? KvartetoResult(s.winner, s.laidA.length, s.laidB.length, s.config.quartets, s.config.star3Margin) : null;

  /// Whether [seat] needs at most one more quartet to win for sure.
  static bool _oneFromWin(KvartetoState s, Seat seat) {
    final mine = s.laidOf(seat).length;
    return mine * 2 <= s.config.quartets && (mine + 1) * 2 > s.config.quartets;
  }

  @override
  List<GameEvent> events(KvartetoState prev, KvartetoAction a, KvartetoState next) {
    final out = <GameEvent>[];
    if (a.by != null) {
      final seat = a.by!;
      final got = next.asks.last.got;
      out.add(GameEvent(GameEventType.moved, seat: seat, pieces: [a.card]));
      out.add(GameEvent(got ? GameEventType.captured : GameEventType.missed, seat: seat, pieces: [a.card]));
      if (got && next.run >= 2) out.add(GameEvent(GameEventType.streak, seat: seat, detail: '${next.run}'));
      for (final s in [seat, seat.other]) {
        for (final q in next.laidOf(s).skip(prev.laidOf(s).length)) {
          out.add(GameEvent(GameEventType.scored, seat: s, pieces: [q]));
        }
        if (!next.over && _oneFromWin(next, s) && !_oneFromWin(prev, s)) {
          out.add(GameEvent(GameEventType.nearWin, seat: s));
        }
      }
    }
    if (next.over) {
      out.add(
        next.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: next.winner),
      );
    } else if (next.turn != prev.turn) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  @override
  KvartetoAction aiAction(KvartetoState s, Seat seat, int level, Prng ai) {
    final legal = legalActions(s, seat);
    if (legal.isEmpty) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final err = s.config.aiErrorPct[level - 1];
    if (ai.nextInt(100) < err) return legal[ai.nextInt(legal.length)];
    // Only what the seat sees: its view (specs/games/kvarteto.md, AI).
    final k = KvartetoKnowledge.fromView(view(s, seat), seat, s.config.aiMemory[level - 1]);
    var best = -1 << 30;
    final top = <KvartetoAction>[];
    for (final a in legal) {
      final v = k.score(a.card);
      if (v > best) {
        best = v;
        top.clear();
      }
      if (v == best) top.add(a);
    }
    return top.length == 1 ? top.single : top[ai.nextInt(top.length)];
  }

  @override
  HintReason explain(KvartetoState s, KvartetoAction action) {
    if (action.by == null) return HintReason.generic;
    final k = KvartetoKnowledge.fromView(view(s, action.by), action.by!, s.config.aiMemory.last);
    return k.has.contains(action.card) ? HintReason.score : HintReason.generic;
  }

  @override
  Map<String, Object?> view(KvartetoState s, Seat? seat) {
    final j = stateToJson(s);
    j['hands'] = {for (final h in Seat.values) h.id: h == seat ? s.handOf(h) : List.filled(s.handOf(h).length, -1)};
    j['stock'] = List.filled(s.stock.length, -1);
    j.remove('rng');
    return j;
  }

  @override
  KvartetoAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const KvartetoAction.timeout();
    return KvartetoAction(Seat.fromId(json['by'] as String), json['card'] as int);
  }

  @override
  Map<String, Object?> actionToJson(KvartetoAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(KvartetoState s) => {
    'quartets': s.config.quartets,
    'hand': s.config.hand,
    'hands': {'a': s.handA, 'b': s.handB},
    'stock': s.stock,
    'laid': {'a': s.laidA, 'b': s.laidB},
    'turn': s.turn.id,
    'run': s.run,
    'asks': [
      for (final k in s.asks) {'by': k.by.id, 'card': k.card, 'got': k.got},
    ],
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
