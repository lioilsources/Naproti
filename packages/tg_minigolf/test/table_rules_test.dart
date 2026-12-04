import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_minigolf/tg_minigolf.dart';

MinigolfTableConfig cfg() => MinigolfTableConfig.fromTuning(defaultTuning.games.minigolf);

List<String> eventsOf(MinigolfTable r, MinigolfV2State s, MinigolfV2Action a, MinigolfV2State n) => [
  for (final e in r.events(s, a, n))
    '${e.type.name}${e.seat == null ? '' : ':${e.seat!.id}'}${e.detail.isEmpty ? '' : ':${e.detail}'}',
];

void main() {
  test('both balls start on the tee, A putts first; only the seat to move has putts', () {
    final r = MinigolfTable();
    final s = r.start(cfg(), 1);
    final h = s.config.hole(1);
    expect(
      [s.hole, s.turn, s.a.x, s.a.y, s.b.x, s.b.y, s.a.done, s.b.done],
      [1, Seat.a, h.sx, h.sy, h.sx, h.sy, false, false],
    );
    expect(r.toMove(s), Seat.a);
    expect(r.legalActions(s, Seat.a), isNotEmpty);
    expect(r.legalActions(s, Seat.b), isEmpty);
    expect(r.view(s, Seat.b).containsKey('rng'), isFalse);
  });

  test('illegal: the other seat, power out of range, aim at the ball', () {
    final r = MinigolfTable();
    final s = r.start(cfg(), 1);
    expect(() => r.apply(s, MinigolfV2Action.putt(Seat.b, s.b.x, s.b.y + 1000, 50)), throwsA(isA<IllegalAction>()));
    expect(() => r.apply(s, MinigolfV2Action.putt(Seat.a, s.a.x, s.a.y + 1000, 0)), throwsA(isA<IllegalAction>()));
    expect(() => r.apply(s, MinigolfV2Action.putt(Seat.a, s.a.x, s.a.y, 50)), throwsA(isA<IllegalAction>()));
  });

  test('a ball at rest passes the turn; the strokes count on', () {
    final r = MinigolfTable();
    final s = r.start(cfg(), 1);
    final a = MinigolfV2Action.putt(Seat.a, s.a.x, s.a.y + 100000, 20);
    final n = r.apply(s, a);
    expect([n.a.strokes, n.a.done, n.last, n.turn], [1, false, 'rest', Seat.b]);
    expect(n.a.y, greaterThan(s.a.y));
    expect(eventsOf(r, s, a, n), ['moved:a', 'turnPassed:b']);
  });

  test('a holed ball lets the other keep putting; both done = next hole, B starts the even one', () {
    final r = MinigolfTable();
    final s0 = r.start(cfg(), 1);
    final h = s0.config.hole(1);
    // A sits 1 cm below the cup; B is already in.
    final s = s0.copyWith(
      a: s0.a.copyWith(x: h.cx, y: h.cy - 1000, strokes: 2),
      b: s0.b.copyWith(done: true, strokes: 3, scores: const [3]),
    );
    final a = MinigolfV2Action.putt(Seat.a, h.cx, h.cy, 1);
    final n = r.apply(s, a);
    expect(
      [n.hole, n.turn, n.a.scores, n.b.scores, n.a.done, n.b.done, n.a.strokes],
      [
        2,
        Seat.b,
        [3],
        [3],
        false,
        false,
        0,
      ],
    );
    final h2 = s0.config.hole(2);
    expect([n.a.x, n.a.y, n.b.x, n.b.y], [h2.sx, h2.sy, h2.sx, h2.sy]);
    expect(eventsOf(r, s, a, n), ['scored:a', 'turnPassed:b']);
  });

  test('the other ball holed: the same seat putts again; the stroke cap picks the ball up', () {
    final r = MinigolfTable();
    final s0 = r.start(cfg(), 1);
    final cap = s0.config.base.maxStrokes;
    final s = s0.copyWith(b: s0.b.copyWith(done: true, strokes: 1, scores: const [1]));
    final a = MinigolfV2Action.putt(Seat.a, s.a.x, s.a.y + 100000, 1);
    final once = r.apply(s, a);
    expect([once.turn, once.a.strokes], [Seat.a, 1]);
    final last = s.copyWith(a: s.a.copyWith(strokes: cap - 1));
    final n = r.apply(last, a);
    expect(
      [n.hole, n.a.scores, n.last],
      [
        2,
        [cap + 1],
        'cap',
      ],
    );
    expect(eventsOf(r, last, a, n), ['missed:a:cap', 'turnPassed:b']);
  });

  test('water: a penalty stroke and back to where the putt started', () {
    final r = MinigolfTable();
    final s0 = r.start(cfg(), 1);
    // Hole 6 has a pond on the left from y = 1500 mm to 1800 mm.
    final s = s0.copyWith(hole: 6, a: s0.a.copyWith(x: 24000, y: 140000), b: s0.b.copyWith(x: 60000, y: 30000));
    final a = MinigolfV2Action.putt(Seat.a, 24000, 240000, 30);
    final n = r.apply(s, a);
    expect([n.last, n.a.strokes, n.a.x, n.a.y, n.turn], ['water', 2, 24000, 140000, Seat.b]);
    expect(eventsOf(r, s, a, n).first, 'missed:a:water');
  });

  test('timeout compares only holes both finished; fewer strokes win', () {
    final r = MinigolfTable();
    final s0 = r.start(cfg(), 1);
    final s = s0.copyWith(
      a: s0.a.copyWith(scores: const [2, 3, 9]),
      b: s0.b.copyWith(scores: const [3, 3]),
    );
    final n = r.apply(s, const MinigolfV2Action.timeout());
    final res = r.result(n)!;
    expect([res.scoreA, res.scoreB, res.winner, res.stars], [5, 6, Seat.a, 0]);
    expect(eventsOf(r, s, const MinigolfV2Action.timeout(), n), ['won:a']);
    expect(() => r.apply(n, const MinigolfV2Action.timeout()), throwsA(isA<IllegalAction>()));
  });

  test('AI: its putt is one of the legal putts at every level; level 5 from the first tee drops it', () {
    final r = MinigolfTable();
    final s = r.start(cfg(), 4);
    for (var level = 1; level <= 5; level++) {
      final a = r.aiAction(s, Seat.a, level, seatAiPrng(4, Seat.a));
      expect(r.legalActions(s, Seat.a), contains(a));
    }
    final best = r.aiAction(s, Seat.a, 5, seatAiPrng(4, Seat.a));
    expect(r.explain(s, best), HintReason.score);
    expect(() => r.aiAction(s, Seat.b, 3, seatAiPrng(4, Seat.b)), throwsA(isA<IllegalAction>()));
  });

  test('actions round-trip through JSON', () {
    final r = MinigolfTable();
    const a = MinigolfV2Action.putt(Seat.b, 1, -2, 77);
    expect(r.actionFromJson(r.actionToJson(a)), a);
    expect(r.actionFromJson({'by': 'timeout'}), const MinigolfV2Action.timeout());
  });
}
