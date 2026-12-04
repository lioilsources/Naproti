import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_had/tg_had.dart';

const cfg = {
  'level': 1,
  'w': 7,
  'h': 9,
  'startInterval': [3, 3, 2, 2, 2],
  'minInterval': [2, 2, 1, 1, 1],
  'speedupEvery': 2,
  'foodPoints': 10,
  'starScores': [30, 20, 10],
  'goal': 3,
  'starEaten': [3, 2],
  'aiFill': [0, 4, 8, 16, 32],
  'aiMiss': [30, 20, 10, 5, 0],
};

Snake snake(List<Cell> body, int dir, {int t = 0, int interval = 3, int eaten = 0}) =>
    Snake(body: body, dir: dir, next: dir, t: t, interval: interval, score: eaten * 10, eaten: eaten, crash: false);

HadV2State state(Snake a, Snake b, Cell food) =>
    HadV2State(config: HadV2Config.fromJson(cfg), a: a, b: b, food: food, over: false, rng: 1);

List<String> types(List<GameEvent> ev) => [for (final e in ev) '${e.type.name}:${e.seat?.id ?? '-'}'];

void main() {
  final r = HadTable();

  test('two snakes start point-symmetric, food on a free cell', () {
    final s = r.init(cfg, 7);
    expect(r.turnModel, TurnModel.realtime);
    expect(r.toMove(s), isNull);
    expect(s.a.body, [(1, 2), (1, 1), (1, 0)]);
    expect(s.b!.body, [(5, 6), (5, 7), (5, 8)]);
    expect([s.a.dir, s.b!.dir, s.a.interval, s.b!.interval], [0, 2, 3, 3]);
    expect(s.a.body.contains(s.food) || s.b!.body.contains(s.food), isFalse);
    expect(r.result(s), isNull);
  });

  test('turns per seat: reversal ignored, B steers its own snake', () {
    var s = r.init(cfg, 7);
    expect(r.apply(s, const HadV2Action.turn(Seat.a, 2)), same(s));
    expect(r.apply(s, const HadV2Action.turn(Seat.b, 0)), same(s));
    s = r.apply(s, const HadV2Action.turn(Seat.b, 1));
    expect([s.a.next, s.b!.next], [0, 1]);
    s = r.apply(s, const HadV2Action.tick(3));
    expect(s.a.head, (1, 3));
    expect(s.b!.head, (6, 6));
    expect(() => r.apply(s, const HadV2Action.tick(0)), throwsA(isA<IllegalAction>()));
  });

  test('seats: 1 has no snake B', () {
    final s = r.init({...cfg, 'seats': 1}, 7);
    expect(s.b, isNull);
    expect(s.a.head, (3, 4));
    expect(() => r.apply(s, const HadV2Action.turn(Seat.b, 1)), throwsA(isA<IllegalAction>()));
  });

  test('a wall crash ends the game and the other snake wins', () {
    final s0 = state(snake([(0, 4), (1, 4), (2, 4)], 3), snake([(6, 6), (6, 7), (6, 8)], 2), (3, 8));
    final s = r.apply(s0, const HadV2Action.tick(3));
    expect(s.over, isTrue);
    expect(s.a.crash, isTrue);
    expect(s.a.body, s0.a.body);
    expect(r.result(s)!.winner, Seat.b);
    expect(types(r.events(s0, const HadV2Action.tick(3), s)), ['missed:a', 'won:b']);
    expect(() => r.apply(s, const HadV2Action.tick(1)), throwsA(isA<IllegalAction>()));
  });

  test('head-on into the same cell crashes both; more food wins, else draw', () {
    final a = snake([(2, 4), (1, 4), (0, 4)], 1);
    final b = snake([(4, 4), (5, 4), (6, 4)], 3);
    final s = r.apply(state(a, b, (3, 0)), const HadV2Action.tick(3));
    expect([s.over, s.a.crash, s.b!.crash], [true, true, true]);
    expect(r.result(s)!.winner, isNull);
    final s2 = r.apply(state(a, snake(b.body, 3, eaten: 1), (3, 0)), const HadV2Action.tick(3));
    expect(r.result(s2)!.winner, Seat.b);
  });

  test("a snake's own tail moves away, the other's tail blocks", () {
    // A turns right onto B's tail cell (3, 4): B moves away the same tick, but its tail still blocks.
    final a = snake([(2, 4), (2, 3), (2, 2)], 1);
    final b = snake([(3, 6), (3, 5), (3, 4)], 0);
    final s = r.apply(state(a, b, (0, 0)), const HadV2Action.tick(3));
    expect(s.a.crash, isTrue);
    expect(s.b!.crash, isFalse);
    expect(s.b!.head, (3, 7));
  });

  test('eating scores, speeds up every speedupEvery, places new food; goal wins', () {
    var s = state(snake([(1, 2), (1, 1), (1, 0)], 0, eaten: 1), snake([(5, 6), (5, 7), (5, 8)], 2), (1, 3));
    final prev = s;
    s = r.apply(s, const HadV2Action.tick(3));
    expect([s.a.eaten, s.a.score, s.a.body.length, s.a.interval], [2, 20, 4, 2]);
    expect(s.food, isNot((1, 3)));
    expect(s.rng, isNot(1));
    expect(types(r.events(prev, const HadV2Action.tick(3), s)), ['scored:a', 'nearWin:a']);
    final g = state(snake([(1, 2), (1, 1), (1, 0)], 0, eaten: 2), snake([(5, 6), (5, 7), (5, 8)], 2), (1, 3));
    final end = r.apply(g, const HadV2Action.tick(3));
    expect(end.over, isTrue);
    expect(end.food, (1, 3));
    final res = r.result(end)!;
    expect([res.winner, res.scoreA, res.scoreB, res.stars], [Seat.a, 3, 0, 3]);
    expect(res.toJson()['winner'], 'a');
  });

  test('timeout: more food wins, equal is a draw', () {
    final s = r.init(cfg, 7);
    final t = r.apply(s, const HadV2Action.timeout());
    expect(r.result(t)!.winner, isNull);
    expect(types(r.events(s, const HadV2Action.timeout(), t)), ['draw:-']);
  });

  test('AI avoids the wall and goes for the food, for both seats', () {
    final s = state(snake([(0, 4), (1, 4), (2, 4)], 3), snake([(6, 4), (5, 4), (4, 4)], 1), (0, 8));
    final da = r.aiAction(s, Seat.a, 5, seatAiPrng(1, Seat.a));
    expect(da, const HadV2Action.turn(Seat.a, 0));
    final db = r.aiAction(s, Seat.b, 5, seatAiPrng(1, Seat.b));
    expect(db.dir, isNot(1));
    expect(db.by, Seat.b);
    for (var level = 1; level <= 5; level++) {
      final x = r.aiAction(s, Seat.a, level, seatAiPrng(9, Seat.a));
      expect(r.aiAction(s, Seat.a, level, seatAiPrng(9, Seat.a)), x);
    }
  });

  test('actions round-trip through JSON', () {
    for (final a in const [HadV2Action.turn(Seat.b, 3), HadV2Action.tick(4), HadV2Action.timeout()]) {
      expect(r.actionFromJson(r.actionToJson(a)), a);
    }
  });

  test('tuning config starts a full-size game', () {
    final s = r.start(HadV2Config.fromTuning(defaultTuning.games.had), 3);
    final g = defaultTuning.games.had;
    expect(s.a.interval, g.startInterval[g.speedLevel - 1]);
    expect(s.config.goal, g.goal);
  });
}
