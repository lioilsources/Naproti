import 'package:table_api/table_api.dart';

/// Závod šneků, specs/games/sneci.md version 2. Pure Dart: no Flutter here (a test checks it).

/// Snails on the track, one per face of the colour die.
const sneciSnails = 6;

/// Each seat picks this many snails.
const sneciPicksPerSeat = 2;

/// Who picks the k-th snail (spec "Průběh"): A, B, B, A.
const sneciDraftOrder = [Seat.a, Seat.b, Seat.b, Seat.a];

class SneciConfig {
  SneciConfig({this.length = 8, this.head = 1, this.extraRolls = const [0, 0]}) {
    if (length < 4 || length > 20) throw ArgumentError.value(length, 'length', '4..20');
    if (head < 0 || head > length - 2) throw ArgumentError.value(head, 'head', '0..length-2');
    if (extraRolls.length != 2 || extraRolls.any((n) => n < 0)) {
      throw ArgumentError.value(extraRolls, 'extraRolls', 'two counts ≥ 0');
    }
  }

  factory SneciConfig.fromJson(Map<String, Object?> j) => SneciConfig(
    length: j['length'] as int? ?? 8,
    head: j['head'] as int? ?? 1,
    extraRolls: (j['extraRolls'] as List?)?.cast<int>() ?? const [0, 0],
  );

  /// Steps from the start (0) to the finish ([length]).
  final int length;

  /// The largest head start a snail gets at the start.
  final int head;

  /// Fair play (8.4, version 2): how often seat A and B roll again when the die shows a snail that is not theirs.
  final List<int> extraRolls;

  Map<String, Object?> toJson() => {'length': length, 'head': head, 'extraRolls': extraRolls};
}

class SneciState {
  const SneciState({
    required this.config,
    required this.pos,
    required this.owner,
    required this.turn,
    required this.plies,
    required this.last,
    required this.over,
    required this.winner,
    required this.rng,
  });

  final SneciConfig config;

  /// Field of each snail 0..5 (0 = start, `length` = finish).
  final List<int> pos;

  /// The seat owning each snail; null = free.
  final List<Seat?> owner;
  final Seat turn;
  final int plies;

  /// The last face rolled (1..6, face k = snail k − 1); 0 before the first roll.
  final int last;
  final bool over;

  /// Null while running or after a draw.
  final Seat? winner;
  final int rng;

  int get picks => owner.where((o) => o != null).length;
  bool get drafting => picks < sneciDraftOrder.length;

  /// Snails of [s] in index order.
  List<int> snailsOf(Seat s) => [
    for (var i = 0; i < sneciSnails; i++)
      if (owner[i] == s) i,
  ];

  /// Free snails in index order.
  List<int> get free => [
    for (var i = 0; i < sneciSnails; i++)
      if (owner[i] == null) i,
  ];

  SneciState copyWith({
    List<int>? pos,
    List<Seat?>? owner,
    Seat? turn,
    int? plies,
    int? last,
    bool? over,
    Seat? winner,
    int? rng,
  }) => SneciState(
    config: config,
    pos: pos ?? this.pos,
    owner: owner ?? this.owner,
    turn: turn ?? this.turn,
    plies: plies ?? this.plies,
    last: last ?? this.last,
    over: over ?? this.over,
    winner: winner ?? this.winner,
    rng: rng ?? this.rng,
  );
}

enum SneciOp { pick, roll, timeout }

/// `{by, op: pick, snail}`, `{by, op: roll}` or `{by: timeout}`.
class SneciAction {
  const SneciAction.pick(Seat this.by, int this.snail) : op = SneciOp.pick;
  const SneciAction.roll(Seat this.by) : op = SneciOp.roll, snail = null;
  const SneciAction.timeout() : op = SneciOp.timeout, by = null, snail = null;

  final SneciOp op;
  final Seat? by;
  final int? snail;

  Map<String, Object?> toJson() => switch (op) {
    SneciOp.timeout => {'by': 'timeout'},
    SneciOp.roll => {'by': by!.id, 'op': 'roll'},
    SneciOp.pick => {'by': by!.id, 'op': 'pick', 'snail': snail},
  };

  @override
  bool operator ==(Object other) => other is SneciAction && other.op == op && other.by == by && other.snail == snail;

  @override
  int get hashCode => Object.hash(op, by, snail);

  @override
  String toString() => toJson().toString();
}

class SneciResult extends TableResult {
  SneciResult(this.winner, this.best, this.plies);

  @override
  final Seat? winner;

  /// The field of each seat's furthest snail.
  final List<int> best;
  final int plies;

  @override
  int get scoreA => best[0];
  @override
  int get scoreB => best[1];
  @override
  int get stars => switch (winner) {
    Seat.a => 3,
    null => 2,
    Seat.b => 1,
  };

  @override
  Map<String, Object?> toJson() => {...baseJson(), 'plies': plies};
}

class SneciRules extends TableRules<SneciState, SneciAction, SneciResult> {
  @override
  String get id => 'sneci';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  @override
  SneciState init(Map<String, Object?> config, int seed) {
    final c = SneciConfig.fromJson(config);
    final r = Prng(seed);
    // Small seeds give small first numbers: two draws are thrown away (spec "Průběh").
    r
      ..nextU32()
      ..nextU32();
    final pos = [for (var i = 0; i < sneciSnails; i++) r.nextInt(c.head + 1)];
    return SneciState(
      config: c,
      pos: List.unmodifiable(pos),
      owner: List.unmodifiable(List<Seat?>.filled(sneciSnails, null)),
      turn: Seat.a,
      plies: 0,
      last: 0,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(SneciState s) => s.over ? null : s.turn;

  @override
  List<SneciAction> legalActions(SneciState s, Seat seat) {
    if (s.over || seat != s.turn) return const [];
    if (!s.drafting) return [SneciAction.roll(seat)];
    return [for (final i in s.free) SneciAction.pick(seat, i)];
  }

  /// The snail [next] moved with its roll, or null when [next] did not come from a roll.
  static ({int snail, int from, int to})? stepOf(SneciState prev, SneciState next) {
    if (next.plies == prev.plies || prev.drafting) return null;
    final i = next.last - 1;
    return (snail: i, from: prev.pos[i], to: next.pos[i]);
  }

  @override
  SneciState apply(SneciState s, SneciAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    if (a.op == SneciOp.timeout) {
      final cmp = _compare(s);
      return s.copyWith(over: true, winner: cmp == 0 ? null : (cmp > 0 ? Seat.a : Seat.b));
    }
    if (a.by != s.turn) throw IllegalAction(id, a.toJson());
    if (a.op == SneciOp.pick) {
      final i = a.snail!;
      if (!s.drafting || i < 0 || i >= sneciSnails || s.owner[i] != null) throw IllegalAction(id, a.toJson());
      final owner = [...s.owner]..[i] = s.turn;
      final k = s.picks + 1;
      return s.copyWith(
        owner: List.unmodifiable(owner),
        turn: k < sneciDraftOrder.length ? sneciDraftOrder[k] : Seat.a,
        plies: s.plies + 1,
      );
    }
    if (s.drafting) throw IllegalAction(id, a.toJson());
    final r = Prng(s.rng);
    var face = 1 + r.nextInt(sneciSnails);
    // Fair play (spec "Průvodce"): a face of somebody else's snail is rolled again, at most extraRolls times.
    for (var k = 0; k < s.config.extraRolls[s.turn.index] && s.owner[face - 1] != s.turn; k++) {
      face = 1 + r.nextInt(sneciSnails);
    }
    final i = face - 1;
    final pos = [...s.pos];
    if (pos[i] < s.config.length) pos[i]++;
    final won = pos[i] == s.config.length && s.pos[i] < s.config.length && s.owner[i] != null;
    return s.copyWith(
      pos: List.unmodifiable(pos),
      turn: won ? s.turn : s.turn.other,
      plies: s.plies + 1,
      last: face,
      over: won,
      winner: won ? s.owner[i] : null,
      rng: r.state,
    );
  }

  /// Positions of [seat]'s snails, furthest first, padded with −1 (spec "Konec a výsledek").
  static List<int> _ranked(SneciState s, Seat seat) {
    final p = [for (final i in s.snailsOf(seat)) s.pos[i]]..sort((x, y) => y - x);
    while (p.length < sneciPicksPerSeat) {
      p.add(-1);
    }
    return p;
  }

  /// > 0 when seat A leads, < 0 when B leads, 0 when level.
  static int _compare(SneciState s) {
    final a = _ranked(s, Seat.a), b = _ranked(s, Seat.b);
    for (var k = 0; k < sneciPicksPerSeat; k++) {
      if (a[k] != b[k]) return a[k] - b[k];
    }
    return 0;
  }

  static int _best(SneciState s, Seat seat) => _ranked(s, seat).first.clamp(0, s.config.length);

  @override
  SneciResult? result(SneciState s) =>
      s.over ? SneciResult(s.winner, [_best(s, Seat.a), _best(s, Seat.b)], s.plies) : null;

  /// Level 1 picks any free snail, levels 2–5 one of the furthest; one AI draw per pick (spec "AI").
  @override
  SneciAction aiAction(SneciState s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    if (!s.drafting) return SneciAction.roll(seat);
    final free = s.free;
    if (level <= 1) return SneciAction.pick(seat, free[ai.nextInt(free.length)]);
    final top = free.map((i) => s.pos[i]).reduce((x, y) => x > y ? x : y);
    final best = [
      for (final i in free)
        if (s.pos[i] == top) i,
    ];
    return SneciAction.pick(seat, best[ai.nextInt(best.length)]);
  }

  @override
  List<GameEvent> events(SneciState prev, SneciAction a, SneciState next) {
    if (a.op == SneciOp.timeout) return [_endEvent(next)];
    final seat = a.by!;
    if (a.op == SneciOp.pick) {
      return [
        GameEvent(GameEventType.moved, seat: seat, pieces: [a.snail!], detail: 'pick'),
        GameEvent(GameEventType.turnPassed, seat: next.turn),
      ];
    }
    final m = stepOf(prev, next)!;
    final owner = prev.owner[m.snail];
    final len = prev.config.length;
    return [
      GameEvent(
        GameEventType.rolled,
        seat: seat,
        pieces: [m.snail],
        // A fair-play reroll changed the first face (spec "Události").
        detail: 1 + Prng(prev.rng).nextInt(sneciSnails) != next.last ? 'again' : '',
      ),
      if (m.to != m.from) GameEvent(GameEventType.moved, seat: owner, pieces: [m.snail], cells: [m.from, m.to]),
      if (owner != null && m.to == len - 1 && m.from != len - 1)
        GameEvent(GameEventType.nearWin, seat: owner, pieces: [m.snail]),
      next.over ? _endEvent(next) : GameEvent(GameEventType.turnPassed, seat: next.turn),
    ];
  }

  GameEvent _endEvent(SneciState s) =>
      s.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: s.winner);

  @override
  Map<String, Object?> view(SneciState s, Seat? seat) => stateToJson(s)..remove('rng');

  @override
  SneciAction actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const SneciAction.timeout();
    final by = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'roll' => SneciAction.roll(by),
      'pick' when json['snail'] is int => SneciAction.pick(by, json['snail'] as int),
      _ => throw IllegalAction(id, json),
    };
  }

  @override
  Map<String, Object?> actionToJson(SneciAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(SneciState s) => {
    'pos': s.pos,
    'owner': s.owner.map((o) => o?.id ?? '.').join(),
    'turn': s.turn.id,
    'plies': s.plies,
    'last': s.last,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
