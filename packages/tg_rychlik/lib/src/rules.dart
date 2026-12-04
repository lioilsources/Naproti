import 'package:table_api/table_api.dart';

import 'model.dart';

export 'model.dart';

/// Rychlík, specs/games/rychlik.md version 1. Pure Dart: no Flutter here (a test checks it).

class RychlikRules extends TableRules<RychlikState, RychlikAction, RychlikResult> {
  @override
  String get id => 'rychlik';
  @override
  int get specVersion => 1;
  @override
  TurnModel get turnModel => TurnModel.simultaneous;

  @override
  RychlikState init(Map<String, Object?> config, int seed) {
    final c = RychlikConfig.fromJson(config);
    final n = c.ranks * c.colors;
    if (c.ranks < 3 || 2 * c.hand + 2 > n || c.row < 1 || c.row > c.hand) {
      throw ArgumentError('rychlik: bad config ${c.ranks}x${c.colors}, hand ${c.hand}, row ${c.row}');
    }
    final r = Prng(seed);
    final deck = r.shuffle([for (var i = 0; i < n; i++) i]);
    final stocks = [deck.sublist(0, c.hand), deck.sublist(c.hand, 2 * c.hand)];
    final piles = [
      [deck[2 * c.hand]],
      [deck[2 * c.hand + 1]],
    ];
    final side = <List<int>>[[], []];
    for (var i = 2 * c.hand + 2; i < n; i++) {
      side[(i - 2 * c.hand - 2) % 2].add(deck[i]);
    }
    final rows = [for (final st in stocks) st.sublist(0, c.row)];
    for (final st in stocks) {
      st.removeRange(0, c.row);
    }
    return RychlikState(
      config: c,
      rows: rows,
      stocks: stocks,
      piles: piles,
      side: side,
      plays: const [0, 0],
      run: 0,
      runSeat: null,
      stalls: 0,
      over: false,
      winner: null,
      rng: r.state,
    );
  }

  @override
  Seat? toMove(RychlikState s) => null;

  /// Legal plays of [seat], ordered by slot then pile.
  List<RychlikAction> plays(RychlikState s, Seat seat) {
    if (s.over) return const [];
    final row = s.rowOf(seat);
    return [
      for (var i = 0; i < row.length; i++)
        if (row[i] >= 0)
          for (var p = 0; p < 2; p++)
            if (s.config.fits(row[i], s.top(p))) RychlikAction.play(seat, i, p),
    ];
  }

  /// Nobody can play: the table flips the side cards (spec "Průběh" 3).
  bool stalled(RychlikState s) => !s.over && plays(s, Seat.a).isEmpty && plays(s, Seat.b).isEmpty;

  @override
  List<RychlikAction> legalActions(RychlikState s, Seat seat) => s.over ? const [] : plays(s, seat);

  @override
  RychlikState apply(RychlikState s, RychlikAction a) {
    if (s.over) throw IllegalAction(id, a.toJson());
    switch (a.op) {
      case RychlikOp.timeout:
        return _end(s, _byCount(s));
      case RychlikOp.wait:
        return s;
      case RychlikOp.flip:
        if (!stalled(s)) throw IllegalAction(id, a.toJson());
        return _flip(s);
      case RychlikOp.play:
        final seat = a.by!;
        final row = s.rowOf(seat);
        if (a.slot < 0 || a.slot >= row.length || a.pile < 0 || a.pile > 1) throw IllegalAction(id, a.toJson());
        final card = row[a.slot];
        if (card < 0 || !s.config.fits(card, s.top(a.pile))) throw IllegalAction(id, a.toJson());
        final rows = [
          for (final r in s.rows) [...r],
        ];
        final stocks = [
          for (final st in s.stocks) [...st],
        ];
        final piles = [
          for (final p in s.piles) [...p],
        ];
        piles[a.pile].add(card);
        final stock = stocks[seat.index];
        rows[seat.index][a.slot] = stock.isEmpty ? -1 : stock.removeAt(0);
        final plays = [...s.plays];
        plays[seat.index]++;
        final next = RychlikState(
          config: s.config,
          rows: rows,
          stocks: stocks,
          piles: piles,
          side: s.side,
          plays: plays,
          run: s.runSeat == seat ? s.run + 1 : 1,
          runSeat: seat,
          stalls: 0,
          over: false,
          winner: null,
          rng: s.rng,
        );
        return next.left(seat) == 0 ? _end(next, seat) : next;
    }
  }

  RychlikState _flip(RychlikState s) {
    final piles = [
      for (final p in s.piles) [...p],
    ];
    final side = [
      for (final p in s.side) [...p],
    ];
    var rng = s.rng;
    if (side[0].isEmpty && side[1].isEmpty) {
      final buried = [...piles[0].sublist(0, piles[0].length - 1), ...piles[1].sublist(0, piles[1].length - 1)];
      if (buried.isEmpty) return _end(s, _byCount(s));
      final r = Prng(s.rng);
      r.shuffle(buried);
      rng = r.state;
      for (var i = 0; i < buried.length; i++) {
        side[i % 2].add(buried[i]);
      }
      piles[0] = [piles[0].last];
      piles[1] = [piles[1].last];
    }
    for (var p = 0; p < 2; p++) {
      if (side[p].isNotEmpty) piles[p].add(side[p].removeLast());
    }
    final next = RychlikState(
      config: s.config,
      rows: s.rows,
      stocks: s.stocks,
      piles: piles,
      side: side,
      plays: s.plays,
      run: 0,
      runSeat: null,
      stalls: s.stalls + 1,
      over: false,
      winner: null,
      rng: rng,
    );
    return next.stalls >= s.config.maxStalls ? _end(next, _byCount(next)) : next;
  }

  static Seat? _byCount(RychlikState s) {
    final a = s.left(Seat.a), b = s.left(Seat.b);
    return a == b ? null : (a < b ? Seat.a : Seat.b);
  }

  RychlikState _end(RychlikState s, Seat? winner) => RychlikState(
    config: s.config,
    rows: s.rows,
    stocks: s.stocks,
    piles: s.piles,
    side: s.side,
    plays: s.plays,
    run: s.run,
    runSeat: s.runSeat,
    stalls: s.stalls,
    over: true,
    winner: winner,
    rng: s.rng,
  );

  @override
  RychlikResult? result(RychlikState s) => s.over
      ? RychlikResult(s.winner, s.plays[0], s.plays[1], s.left(Seat.a), s.left(Seat.b), s.config.starMargin)
      : null;

  /// After [a] (a legal play): does another card of the own row fit a new top? Does the other row miss pile p?
  ({bool chain, bool block}) _look(RychlikState s, RychlikAction a) {
    final c = s.config;
    final card = s.rowOf(a.by!)[a.slot];
    final tops = [for (var p = 0; p < 2; p++) p == a.pile ? card : s.top(p)];
    final row = s.rowOf(a.by!);
    var chain = false;
    for (var i = 0; i < row.length; i++) {
      if (i != a.slot && row[i] >= 0 && (c.fits(row[i], tops[0]) || c.fits(row[i], tops[1]))) chain = true;
    }
    final block = !s.rowOf(a.by!.other).any((x) => x >= 0 && c.fits(x, card));
    return (chain: chain, block: block);
  }

  @override
  RychlikAction aiAction(RychlikState s, Seat seat, int level, Prng ai) {
    if (s.over) throw IllegalAction(id, {'by': seat.id, 'level': level});
    final legal = plays(s, seat);
    if (legal.isEmpty) return RychlikAction.wait(seat);
    if (ai.nextInt(100) < s.config.aiMissPct[level - 1]) return RychlikAction.wait(seat);
    if (level < s.config.aiSmartFrom) return legal[ai.nextInt(legal.length)];
    var best = legal.first;
    var bestV = -1;
    for (final a in legal) {
      final l = _look(s, a);
      final v = (l.chain ? 2 : 0) + (l.block ? 1 : 0);
      if (v > bestV) {
        bestV = v;
        best = a;
      }
    }
    return best;
  }

  @override
  List<GameEvent> events(RychlikState prev, RychlikAction a, RychlikState next) {
    final out = <GameEvent>[];
    switch (a.op) {
      case RychlikOp.wait:
        return out;
      case RychlikOp.timeout:
        break;
      case RychlikOp.play:
        final seat = a.by!;
        out.add(GameEvent(GameEventType.moved, seat: seat, pieces: [prev.rowOf(seat)[a.slot]], cells: [a.pile]));
        if (next.run >= next.config.streak) out.add(GameEvent(GameEventType.streak, seat: seat, detail: '${next.run}'));
        final left = next.left(seat);
        if (left >= 1 && left <= next.config.nearWin) out.add(GameEvent(GameEventType.nearWin, seat: seat));
      case RychlikOp.flip:
        final cells = [
          for (var p = 0; p < 2; p++)
            if (next.piles[p].length != prev.piles[p].length || next.top(p) != prev.top(p)) p,
        ];
        if (cells.isNotEmpty) {
          final shuffled = prev.side[0].isEmpty && prev.side[1].isEmpty;
          out.add(GameEvent(GameEventType.blocked, cells: cells, detail: shuffled ? 'shuffle' : 'stall'));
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
  HintReason explain(RychlikState s, RychlikAction action) {
    if (action.op != RychlikOp.play || s.over) return HintReason.generic;
    final l = _look(s, action);
    if (l.chain) return HintReason.develop;
    return l.block ? HintReason.block : HintReason.generic;
  }

  /// Open rows and tops are public; draw and side piles show only their counts (face down for both).
  @override
  Map<String, Object?> view(RychlikState s, Seat? seat) => stateToJson(s)
    ..remove('rng')
    ..remove('stocks')
    ..remove('side')
    ..['stockCount'] = {'a': s.stocks[0].length, 'b': s.stocks[1].length}
    ..['sideCount'] = [s.side[0].length, s.side[1].length];

  @override
  RychlikAction actionFromJson(Map<String, Object?> json) {
    final by = json['by'] as String;
    if (by == 'timeout') return const RychlikAction.timeout();
    if (by == 'clock') {
      if (json['op'] != 'flip') throw FormatException('rychlik: unknown clock op ${json['op']}');
      return const RychlikAction.flip();
    }
    final seat = Seat.fromId(by);
    return switch (json['op']) {
      'play' => RychlikAction.play(seat, json['slot'] as int, json['pile'] as int),
      'wait' => RychlikAction.wait(seat),
      _ => throw FormatException('rychlik: unknown op ${json['op']}'),
    };
  }

  @override
  Map<String, Object?> actionToJson(RychlikAction action) => action.toJson();

  @override
  Map<String, Object?> stateToJson(RychlikState s) => {
    'rows': {'a': s.rows[0], 'b': s.rows[1]},
    'stocks': {'a': s.stocks[0], 'b': s.stocks[1]},
    'piles': s.piles,
    'side': s.side,
    'plays': {'a': s.plays[0], 'b': s.plays[1]},
    'run': s.run,
    'runSeat': s.runSeat?.id ?? '',
    'stalls': s.stalls,
    'over': s.over,
    'winner': s.over ? (s.winner?.id ?? 'draw') : '',
    'rng': s.rng,
  };
}
