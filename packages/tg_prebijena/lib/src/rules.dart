import 'package:table_api/table_api.dart';

/// Přebíjená (War), specs/games/prebijena.md version 1. Pure Dart: no Flutter here (a test checks it).

class PrebijenaConfig {
  const PrebijenaConfig({this.ranks = 8, this.suits = 4, this.warHidden = 1});

  factory PrebijenaConfig.fromJson(Map<String, Object?> j) => PrebijenaConfig(
    ranks: j['ranks'] as int? ?? 8,
    suits: j['suits'] as int? ?? 4,
    warHidden: j['warHidden'] as int? ?? 1,
  );

  final int ranks, suits, warHidden;

  int get cards => ranks * suits;
}

/// One seat's flips in a battle: each flip is a list of cards, the last face up, the others face down.
typedef Flips = List<List<int>>;

class PrebijenaState {
  const PrebijenaState({
    required this.config,
    required this.piles,
    required this.table,
    required this.last,
    required this.lastWinner,
    required this.run,
    required this.battles,
    required this.flips,
    required this.over,
    required this.winner,
    required this.byCap,
    required this.rng,
  });

  final PrebijenaConfig config;

  /// Face-down piles, index 0 = top card.
  final Map<Seat, List<int>> piles;

  /// The battle being played.
  final Map<Seat, Flips> table;

  /// The last decided battle (the UI shows it, then sends it to [lastWinner]).
  final Map<Seat, Flips> last;
  final Seat? lastWinner;

  /// Battles won in a row.
  final Map<Seat, int> run;
  final int battles, flips;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final bool byCap;
  final int rng;

  int valueOf(int card) => card % config.ranks + 1;
  int suitOf(int card) => card ~/ config.ranks;

  /// Cards of [s]: pile plus own cards in the battle on the table.
  int cardsOf(Seat s) => piles[s]!.length + table[s]!.fold(0, (n, f) => n + f.length);

  /// True when [s] may flip now (it has not flipped more than the other seat).
  bool mayFlip(Seat s) => !over && table[s]!.length <= table[s.other]!.length && piles[s]!.isNotEmpty;

  /// True while a tie waits for both seats to flip again.
  bool get atWar => table[Seat.a]!.isNotEmpty && table[Seat.a]!.length == table[Seat.b]!.length;

  PrebijenaState copyWith({
    Map<Seat, List<int>>? piles,
    Map<Seat, Flips>? table,
    Map<Seat, Flips>? last,
    Seat? lastWinner,
    Map<Seat, int>? run,
    int? battles,
    int? flips,
    bool? over,
    Seat? winner,
    bool? byCap,
    int? rng,
  }) => PrebijenaState(
    config: config,
    piles: piles ?? this.piles,
    table: table ?? this.table,
    last: last ?? this.last,
    lastWinner: lastWinner ?? this.lastWinner,
    run: run ?? this.run,
    battles: battles ?? this.battles,
    flips: flips ?? this.flips,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    byCap: byCap ?? this.byCap,
    rng: rng ?? this.rng,
  );
}

/// `{by: a|b, op: flip}` or `{by: timeout}`.
class PrebijenaAction {
  const PrebijenaAction(Seat this.by);
  const PrebijenaAction.timeout() : by = null;

  final Seat? by;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'op': 'flip'};

  @override
  bool operator ==(Object other) => other is PrebijenaAction && other.by == by;

  @override
  int get hashCode => by.hashCode;
}

class PrebijenaResult extends TableResult {
  PrebijenaResult(this.winner, this.scoreA, this.scoreB, this.cards, this.byCap);

  @override
  final Seat? winner;
  @override
  final int scoreA, scoreB;
  final int cards;
  final bool byCap;

  @override
  int get stars => switch (winner) {
    Seat.a => byCap ? 2 : 3,
    null => 1,
    Seat.b => 0,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'cards': cards, 'byCap': byCap};
}

class PrebijenaRules extends TableRules<PrebijenaState, PrebijenaAction, PrebijenaResult> {
  @override
  String get id => 'prebijena';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  static const _empty = <Seat, Flips>{Seat.a: [], Seat.b: []};

  @override
  PrebijenaState init(Map<String, Object?> config, int seed) {
    final c = PrebijenaConfig.fromJson(config);
    if (c.ranks < 1 || c.suits < 1 || c.cards.isOdd || c.warHidden < 0) {
      throw ArgumentError('prebijena: ${c.ranks}×${c.suits} must be an even deck');
    }
    final r = Prng(seed);
    final deck = r.shuffle(List<int>.generate(c.cards, (i) => i));
    return PrebijenaState(
      config: c,
      piles: {
        Seat.a: [for (var i = 0; i < deck.length; i += 2) deck[i]],
        Seat.b: [for (var i = 1; i < deck.length; i += 2) deck[i]],
      },
      table: _empty,
      last: _empty,
      lastWinner: null,
      run: const {Seat.a: 0, Seat.b: 0},
      battles: 0,
      flips: 0,
      over: false,
      winner: null,
      byCap: false,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(PrebijenaState s) => null;

  @override
  List<PrebijenaAction> legalActions(PrebijenaState s, Seat seat) =>
      s.mayFlip(seat) ? [PrebijenaAction(seat)] : const [];

  @override
  PrebijenaState apply(PrebijenaState s, PrebijenaAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.by == null) return _timeout(s);
    final seat = a.by!;
    if (!s.mayFlip(seat)) throw IllegalAction(id, a.toJson());
    final pile = s.piles[seat]!;
    final war = s.table[seat]!.isNotEmpty;
    final hidden = war ? _min(s.config.warHidden, pile.length - 1) : 0;
    final flip = pile.sublist(0, hidden + 1);
    final piles = {...s.piles, seat: pile.sublist(hidden + 1)};
    final table = {
      ...s.table,
      seat: [...s.table[seat]!, flip],
    };
    final next = s.copyWith(piles: piles, table: table, flips: s.flips + 1);
    if (table[Seat.a]!.length != table[Seat.b]!.length) return next;
    return _resolve(next);
  }

  static int _min(int a, int b) => a < b ? a : b;

  PrebijenaState _resolve(PrebijenaState s) {
    final va = s.valueOf(s.table[Seat.a]!.last.last), vb = s.valueOf(s.table[Seat.b]!.last.last);
    if (va == vb) {
      final emptyA = s.piles[Seat.a]!.isEmpty, emptyB = s.piles[Seat.b]!.isEmpty;
      if (!emptyA && !emptyB) return s; // war: both flip again
      if (emptyA && emptyB) return s.copyWith(over: true);
      final w = emptyA ? Seat.b : Seat.a;
      final won = [..._flat(s.table[w]!), ..._flat(s.table[w.other]!)];
      return s.copyWith(
        piles: {
          ...s.piles,
          w: [...s.piles[w]!, ...won],
        },
        table: _empty,
        last: s.table,
        lastWinner: w,
        run: {w: s.run[w]! + 1, w.other: 0},
        battles: s.battles + 1,
        over: true,
        winner: w,
      );
    }
    final w = va > vb ? Seat.a : Seat.b;
    final r = Prng(s.rng);
    final won = r.shuffle([..._flat(s.table[w]!), ..._flat(s.table[w.other]!)]);
    final piles = {
      ...s.piles,
      w: [...s.piles[w]!, ...won],
    };
    final out = piles[w.other]!.isEmpty;
    return s.copyWith(
      piles: piles,
      table: _empty,
      last: s.table,
      lastWinner: w,
      run: {w: s.run[w]! + 1, w.other: 0},
      battles: s.battles + 1,
      over: out,
      winner: out ? w : null,
      rng: r.state,
    );
  }

  PrebijenaState _timeout(PrebijenaState s) {
    final a = s.cardsOf(Seat.a), b = s.cardsOf(Seat.b);
    return s.copyWith(over: true, byCap: true, winner: a == b ? null : (a > b ? Seat.a : Seat.b));
  }

  static List<int> _flat(Flips f) => [for (final x in f) ...x];

  @override
  PrebijenaResult? result(PrebijenaState s) =>
      s.over ? PrebijenaResult(s.winner, s.cardsOf(Seat.a), s.cardsOf(Seat.b), s.config.cards, s.byCap) : null;

  @override
  List<GameEvent> events(PrebijenaState prev, PrebijenaAction a, PrebijenaState next) {
    if (a.by == null) return [_endEvent(next)];
    final seat = a.by!;
    final war = prev.table[seat]!.isNotEmpty;
    final mine = prev.table[seat]!.length < next.table[seat]!.length
        ? next.table[seat]!.last
        : next.last[seat]!.last; // the battle was decided by this flip
    final out = <GameEvent>[
      GameEvent(GameEventType.moved, seat: seat, pieces: [mine.last], detail: war ? 'war' : ''),
    ];
    final decided = next.battles > prev.battles;
    if (decided) {
      final w = next.lastWinner!;
      final battle = next.last;
      out.add(
        GameEvent(
          GameEventType.captured,
          seat: w,
          pieces: [..._flat(battle[w]!), ..._flat(battle[w.other]!)],
          detail:
              battle[Seat.a]!.length > 1 ||
                  next.valueOf(battle[Seat.a]!.last.last) == next.valueOf(battle[Seat.b]!.last.last)
              ? 'war'
              : '',
        ),
      );
      if (next.run[w]! >= 3) out.add(GameEvent(GameEventType.streak, seat: w, detail: '${next.run[w]}'));
    } else if (next.table[Seat.a]!.length == next.table[Seat.b]!.length && next.table[Seat.a]!.isNotEmpty) {
      out.add(
        GameEvent(
          GameEventType.matched,
          pieces: [next.table[Seat.a]!.last.last, next.table[Seat.b]!.last.last],
          detail: 'war',
        ),
      );
    }
    if (next.over) out.add(_endEvent(next));
    return out;
  }

  GameEvent _endEvent(PrebijenaState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  PrebijenaAction aiAction(PrebijenaState s, Seat seat, int level, Prng ai) {
    if (!s.mayFlip(seat)) throw IllegalAction(id, {'by': seat.id, 'level': level});
    return PrebijenaAction(seat);
  }

  @override
  Map<String, Object?> view(PrebijenaState s, Seat? seat) {
    // Pile order and face-down cards are hidden from both seats alike.
    List<List<int>> open(Flips f) => [
      for (final x in f) [for (var i = 0; i < x.length; i++) i == x.length - 1 ? x[i] : -1],
    ];
    final j = stateToJson(s);
    j['piles'] = {for (final t in Seat.values) t.id: s.piles[t]!.length};
    j['table'] = {for (final t in Seat.values) t.id: open(s.table[t]!)};
    j['last'] = {for (final t in Seat.values) t.id: open(s.last[t]!), 'winner': s.lastWinner?.id ?? ''};
    j.remove('rng');
    return j;
  }

  @override
  PrebijenaAction actionFromJson(Map<String, Object?> json) => switch (json['by']) {
    'timeout' => const PrebijenaAction.timeout(),
    final String by when json['op'] == 'flip' => PrebijenaAction(Seat.fromId(by)),
    _ => throw IllegalAction(id, json),
  };

  @override
  Map<String, Object?> actionToJson(PrebijenaAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PrebijenaState s) => {
    'ranks': s.config.ranks,
    'suits': s.config.suits,
    'warHidden': s.config.warHidden,
    'piles': {for (final t in Seat.values) t.id: s.piles[t]},
    'table': {for (final t in Seat.values) t.id: s.table[t]},
    'last': {for (final t in Seat.values) t.id: s.last[t], 'winner': s.lastWinner?.id ?? ''},
    'run': {for (final t in Seat.values) t.id: s.run[t]},
    'battles': s.battles,
    'flips': s.flips,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'byCap': s.byCap,
    'rng': s.rng,
  };
}
