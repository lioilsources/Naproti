import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_posuvne/tg_posuvne.dart';

final rules = PosuvneTable();
final g = defaultTuning.games.posuvne;

PosuvneTableState fresh({int shuffle = 12, int seed = 5}) => rules.init({
  'size': 3,
  'shuffle': shuffle,
  'aiErrorPct': g.aiErrorPct,
  'aiBudget': g.aiBudget,
  'nearDist': 3,
}, seed);

/// A state with seat A's board set to [tiles] (B keeps the shuffle).
PosuvneTableState withA(PosuvneTableState s, List<int> tiles) => PosuvneTableState(
  config: s.config,
  tilesA: tiles,
  tilesB: s.tilesB,
  movesA: 0,
  movesB: 0,
  par: s.par,
  winner: null,
  over: false,
  rng: s.rng,
);

void main() {
  test('both seats start on the same shuffle; it matches GTT on 4 × 4', () {
    final s = fresh();
    expect(s.tilesA, s.tilesB);
    expect(isSolvedBoard(s.tilesA), isFalse);
    expect(s.tilesA.toSet(), {0, 1, 2, 3, 4, 5, 6, 7, 8});
    final gtt = PosuvneRules();
    for (final seed in [1, 7, 21, 806]) {
      final a = gtt.start(PosuvneConfig(shuffleMoves: const [12, 30], level: 2), seed);
      final b = rules.init({'size': 4, 'shuffle': 30}, seed);
      expect(b.tilesA, a.tiles);
      expect(b.par, a.par);
      expect(b.rng, a.rng);
    }
  });

  test('a move changes only the own board; illegal moves throw', () {
    final s = fresh();
    final legal = rules.legalActions(s, Seat.a);
    expect(legal.map((a) => a.tile).toList(), movableTiles(s.tilesA, 3));
    final n = rules.apply(s, legal.first);
    expect(n.movesA, 1);
    expect(n.movesB, 0);
    expect(n.tilesB, s.tilesB);
    expect(n.tilesA, isNot(s.tilesA));
    final far = s.tilesA.firstWhere((t) => t != 0 && !movableTiles(s.tilesA, 3).contains(t));
    expect(() => rules.apply(s, PosuvneTableAction(Seat.b, far)), throwsA(isA<IllegalAction>()));
    expect(() => rules.apply(s, PosuvneTableAction(Seat.a, 0)), throwsA(isA<IllegalAction>()));
  });

  test('the first to solve wins; events moved, won', () {
    final s = withA(fresh(), [1, 2, 3, 4, 5, 6, 7, 0, 8]);
    final n = rules.apply(s, const PosuvneTableAction(Seat.a, 8));
    expect(n.over, isTrue);
    expect(n.winner, Seat.a);
    final ev = rules.events(s, const PosuvneTableAction(Seat.a, 8), n).map((e) => e.type).toList();
    expect(ev, [GameEventType.moved, GameEventType.won]);
    final r = rules.result(n)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 3);
    expect(r.scoreA, 1000);
    expect(r.scoreB, 0);
    expect(rules.legalActions(n, Seat.b), isEmpty);
    expect(
      () => rules.apply(n, PosuvneTableAction(Seat.b, rules.legalActions(s, Seat.b).first.tile)),
      throwsA(isA<IllegalAction>()),
    );
  });

  test('nearWin when a board comes within near_dist', () {
    final s = withA(fresh(), [0, 2, 3, 1, 4, 5, 7, 8, 6]);
    expect(s.distanceOf(Seat.a), 4);
    const a = PosuvneTableAction(Seat.a, 1);
    final n = rules.apply(s, a);
    expect(n.distanceOf(Seat.a), 3);
    expect(rules.events(s, a, n).map((e) => e.type), [GameEventType.moved, GameEventType.nearWin]);
    expect(rules.events(s, a, n).first.cells, [3, 0]);
  });

  test('timeout ends in a draw without stars', () {
    final s = fresh();
    final n = rules.apply(s, const PosuvneTableAction.timeout());
    expect(rules.events(s, const PosuvneTableAction.timeout(), n).single.type, GameEventType.draw);
    final r = rules.result(n)!;
    expect(r.winner, isNull);
    expect(r.stars, 0);
  });

  test('stars follow GTT: par 3, twice par 2, else 1', () {
    PosuvneTableResult r(int moves) => PosuvneTableResult(winner: Seat.a, movesA: moves, movesB: 0, par: 10);
    expect([r(10).stars, r(20).stars, r(21).stars], [3, 2, 1]);
    expect(r(21).scoreA, 890);
    expect(r(500).scoreA, 100);
  });

  test('the best AI solves within the shortest path; weaker levels still move legally', () {
    var s = fresh(shuffle: 26, seed: 9);
    final ai = seatAiPrng(9, Seat.b);
    var k = 0;
    while (!s.over && k < 60) {
      s = rules.apply(s, rules.aiAction(s, Seat.b, 5, ai));
      k++;
    }
    expect(s.winner, Seat.b);
    expect(s.movesB, lessThanOrEqualTo(s.par));
    var w = fresh(shuffle: 26, seed: 9);
    final weak = seatAiPrng(9, Seat.a);
    for (var i = 0; i < 20 && !w.over; i++) {
      final a = rules.aiAction(w, Seat.a, 1, weak);
      expect(rules.legalActions(w, Seat.a), contains(a));
      w = rules.apply(w, a);
    }
  });

  test('solver: optimal on a known position, greedy fallback on a tiny budget', () {
    expect(optimalMove([1, 2, 3, 4, 5, 6, 7, 0, 8], 3, 1000), 8);
    expect(optimalMove(solvedBoard(3), 3, 1000), isNull);
    final t = fresh(shuffle: 40, seed: 3).tilesA;
    expect(movableTiles(t, 3), contains(rules.bestTile(fresh(shuffle: 40, seed: 3), Seat.a)));
    expect(movableTiles(t, 3), contains(greedyMove(t, 3)));
  });

  test('slideLine moves the tiles between a tap and the gap', () {
    final t = [1, 2, 3, 4, 5, 6, 0, 7, 8];
    expect(slideLine(t, 3, 8), [7, 8]);
    expect(slideLine(t, 3, 0), [4, 1]);
    expect(slideLine(t, 3, 4), isEmpty);
    expect(slideLine(t, 3, 6), isEmpty);
  });

  test('explain: a solving move scores, others develop', () {
    final s = withA(fresh(), [1, 2, 3, 4, 5, 6, 7, 0, 8]);
    expect(rules.explain(s, const PosuvneTableAction(Seat.a, 8)), HintReason.score);
    expect(rules.explain(s, const PosuvneTableAction(Seat.a, 5)), HintReason.develop);
  });

  test('state and actions are JSON round-trips', () {
    final s = fresh();
    expect(rules.view(s, Seat.a), rules.stateToJson(s));
    for (final a in [const PosuvneTableAction(Seat.b, 4), const PosuvneTableAction.timeout()]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
  });
}
