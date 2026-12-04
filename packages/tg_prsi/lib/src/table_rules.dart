import 'package:table_api/table_api.dart';

import 'rules.dart';

/// specs/games/prsi.md, version 2: the vendored GTT rules (rules.dart, version 1) behind contract v2.
/// GTT's `player` is seat A, `ai` is seat B. Hands and the draw pile are hidden: the UI draws only from [PrsiTable.view].
/// Pure Dart: no Flutter here.

String _sideOf(Seat s) => s == Seat.a ? 'player' : 'ai';
Seat _seatOf(String side) => side == 'player' ? Seat.a : Seat.b;

class PrsiV2State {
  const PrsiV2State(this.inner);

  final PrsiState inner;

  Seat get turn => _seatOf(inner.turn);
  bool get over => inner.over;
  List<int> hand(Seat s) => inner.hand(_sideOf(s));
  List<int> get pile => inner.pile;
  List<int> get deck => inner.deck;
  int get suit => inner.suit;
  int get sevens => inner.sevens;
  bool get ace => inner.ace;
  int get round => inner.round;
  int wins(Seat s) => s == Seat.a ? inner.playerWins : inner.aiWins;

  /// Winner of the last finished round, or null.
  Seat? get last => inner.last == '' ? null : _seatOf(inner.last);

  Map<String, Object?> toJson() => {
    'deck': [...inner.deck],
    'a': [...inner.player],
    'b': [...inner.ai],
    'pile': [...inner.pile],
    'suit': inner.suit,
    'sevens': inner.sevens,
    'ace': inner.ace,
    'turn': turn.id,
    'starter': _seatOf(inner.starter).id,
    'round': inner.round,
    'winsA': inner.playerWins,
    'winsB': inner.aiWins,
    'last': last?.id ?? '',
    'over': inner.over,
    'rng': inner.rng,
  };
}

/// `{by, op: play, card, suit}`, `{by, op: draw}`, `{by, op: stand}` or `{by: timeout}`.
class PrsiV2Action {
  const PrsiV2Action.play(Seat this.by, this.card, [this.suit = -1]) : op = 'play';
  const PrsiV2Action.draw(Seat this.by) : op = 'draw', card = -1, suit = -1;
  const PrsiV2Action.stand(Seat this.by) : op = 'stand', card = -1, suit = -1;
  const PrsiV2Action.timeout() : by = null, op = '', card = -1, suit = -1;

  /// Null for timeout.
  final Seat? by;
  final String op;
  final int card;

  /// Chosen suit for a svršek (0–3), −1 otherwise.
  final int suit;

  bool get isPlay => op == 'play';
  bool get isDraw => op == 'draw';
  bool get isStand => op == 'stand';

  PrsiAction get inner => switch (op) {
    'play' => PrsiAction.play(_sideOf(by!), card, suit),
    'draw' => PrsiAction.draw(_sideOf(by!)),
    'stand' => PrsiAction.stand(_sideOf(by!)),
    _ => const PrsiAction.timeout(),
  };

  static PrsiV2Action fromInner(PrsiAction a, {Seat? as}) {
    if (a.by == 'timeout') return const PrsiV2Action.timeout();
    final seat = as ?? _seatOf(a.by);
    return switch (a.op) {
      'play' => PrsiV2Action.play(seat, a.card, a.suit),
      'draw' => PrsiV2Action.draw(seat),
      _ => PrsiV2Action.stand(seat),
    };
  }

  Map<String, Object?> toJson() => switch (op) {
    'play' => {'by': by!.id, 'op': op, 'card': card, 'suit': suit},
    'draw' || 'stand' => {'by': by!.id, 'op': op},
    _ => {'by': 'timeout'},
  };

  @override
  bool operator ==(Object other) =>
      other is PrsiV2Action && other.by == by && other.op == op && other.card == card && other.suit == suit;

  @override
  int get hashCode => Object.hash(by, op, card, suit);

  @override
  String toString() => toJson().toString();
}

class PrsiV2Result extends TableResult {
  PrsiV2Result(this.inner);

  final PrsiResult inner;

  @override
  Seat? get winner => inner.winner == 'draw' ? null : _seatOf(inner.winner);

  /// Rounds won.
  @override
  int get scoreA => inner.playerWins;
  @override
  int get scoreB => inner.aiWins;
  @override
  int get stars => inner.stars;

  @override
  Map<String, Object?> toJson() => baseJson();
}

class PrsiTable extends TableRules<PrsiV2State, PrsiV2Action, PrsiV2Result> {
  final rules = PrsiRules();

  @override
  String get id => 'prsi';
  @override
  int get specVersion => 2;
  @override
  TurnModel get turnModel => TurnModel.turns;

  PrsiConfig? _config;
  PrsiConfig get config => _config ?? (throw StateError('prsi: init first'));

  @override
  PrsiV2State init(Map<String, Object?> config, int seed) {
    _config = PrsiConfig.fromJson(config);
    return PrsiV2State(rules.init(config, seed));
  }

  /// Starts from a config object (the UI reads tuning.yaml).
  PrsiV2State start(PrsiConfig c, int seed) {
    _config = c;
    return PrsiV2State(rules.start(c, seed));
  }

  @override
  Seat? toMove(PrsiV2State s) => s.over ? null : s.turn;

  @override
  List<PrsiV2Action> legalActions(PrsiV2State s, Seat seat) =>
      s.over || seat != s.turn ? const [] : [for (final a in rules.legalActions(s.inner)) PrsiV2Action.fromInner(a)];

  @override
  PrsiV2State apply(PrsiV2State s, PrsiV2Action action) {
    try {
      return PrsiV2State(rules.apply(s.inner, action.inner));
    } on IllegalAction {
      throw IllegalAction(id, action.toJson());
    }
  }

  /// The state as GTT's AI sees it when seat A plays: the AI only knows the `ai` side.
  PrsiState _mirror(PrsiState s) => s.copyWith(
    player: s.ai,
    ai: s.player,
    playerWins: s.aiWins,
    aiWins: s.playerWins,
    turn: s.turn == 'ai' ? 'player' : 'ai',
  );

  @override
  PrsiV2Action aiAction(PrsiV2State s, Seat seat, int level, Prng ai) {
    if (s.over || seat != s.turn) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final view = seat == Seat.b ? s.inner : _mirror(s.inner);
    return PrsiV2Action.fromInner(rules.aiAction(view, level, ai), as: seat);
  }

  @override
  PrsiV2Result? result(PrsiV2State s) {
    final r = rules.result(s.inner);
    return r == null ? null : PrsiV2Result(r);
  }

  static String _kind(int card) => switch (rankOf(card)) {
    prsiSeven => 'seven',
    prsiAce => 'ace',
    prsiQueen => 'queen',
    _ => '',
  };

  @override
  List<GameEvent> events(PrsiV2State prev, PrsiV2Action action, PrsiV2State next) {
    final out = <GameEvent>[];
    final by = action.by;
    final roundWon = next.wins(Seat.a) + next.wins(Seat.b) > prev.wins(Seat.a) + prev.wins(Seat.b);
    if (by != null) {
      if (action.isPlay) {
        out.add(GameEvent(GameEventType.moved, seat: by, pieces: [action.card], detail: _kind(action.card)));
        if (!roundWon && next.hand(by).length == 1) out.add(GameEvent(GameEventType.nearWin, seat: by));
      } else if (action.isDraw) {
        final n = next.hand(by).length - prev.hand(by).length;
        out.add(GameEvent(GameEventType.missed, seat: by, pieces: [n], detail: prev.sevens > 0 ? 'sevens' : ''));
      } else {
        out.add(GameEvent(GameEventType.blocked, seat: by, detail: 'ace'));
      }
      if (roundWon) {
        out.add(GameEvent(GameEventType.scored, seat: by, pieces: [next.wins(Seat.a), next.wins(Seat.b)]));
      }
    }
    if (next.over) {
      final r = result(next)!;
      out.add(r.winner == null ? const GameEvent(GameEventType.draw) : GameEvent(GameEventType.won, seat: r.winner));
    } else if (by != null) {
      out.add(GameEvent(GameEventType.turnPassed, seat: next.turn));
    }
    return out;
  }

  /// Seven or ace: the opponent has to answer (threat); the last card: the round (score); else generic.
  @override
  HintReason explain(PrsiV2State s, PrsiV2Action action) {
    if (!action.isPlay) return HintReason.generic;
    if (s.hand(action.by!).length == 1) return HintReason.score;
    final r = rankOf(action.card);
    return r == prsiSeven || r == prsiAce ? HintReason.threat : HintReason.generic;
  }

  /// No hand of the other seat, no order of the draw pile, no `rng` (it would give the reshuffles away).
  /// [seat] null = public view without any hand.
  @override
  Map<String, Object?> view(PrsiV2State s, Seat? seat) => {
    if (seat != null) 'hand': [...s.hand(seat)],
    'count': {'a': s.hand(Seat.a).length, 'b': s.hand(Seat.b).length},
    'deck': s.deck.length,
    'pile': [...s.pile],
    'suit': s.suit,
    'sevens': s.sevens,
    'ace': s.ace,
    'turn': s.turn.id,
    'round': s.round,
    'wins': {'a': s.wins(Seat.a), 'b': s.wins(Seat.b)},
    'last': s.last?.id ?? '',
    'over': s.over,
  };

  @override
  PrsiV2Action actionFromJson(Map<String, Object?> json) {
    if (json['by'] == 'timeout') return const PrsiV2Action.timeout();
    final seat = Seat.fromId(json['by'] as String);
    return switch (json['op']) {
      'play' => PrsiV2Action.play(seat, json['card'] as int, (json['suit'] as int?) ?? -1),
      'draw' => PrsiV2Action.draw(seat),
      'stand' => PrsiV2Action.stand(seat),
      final op => throw IllegalAction(id, {'by': seat.id, 'op': op}),
    };
  }

  @override
  Map<String, Object?> actionToJson(PrsiV2Action action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(PrsiV2State s) => s.toJson();
}
