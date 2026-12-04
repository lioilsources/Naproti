import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_pretahovana/tg_pretahovana.dart';

final rules = PretahovanaRules();

const small = {'goal': 6, 'windowTicks': 2, 'cap': 2, 'gameTicks': 40, 'nearPct': 50, 'comebackPct': 50};

PretahovanaState tap(PretahovanaState s, Seat seat, [int n = 1]) {
  for (var i = 0; i < n; i++) {
    s = rules.apply(s, PretahovanaAction.tap(seat));
  }
  return s;
}

/// One window: A taps [a] times, B taps [b] times, then the window's ticks pass.
PretahovanaState window(PretahovanaState s, int a, int b) =>
    rules.apply(tap(tap(s, Seat.a, a), Seat.b, b), PretahovanaAction.tick(s.config.windowTicks));

List<GameEventType> types(List<GameEvent> e) => [for (final x in e) x.type];

void main() {
  test('init: rope in the centre, simultaneous, nobody to move', () {
    final s = rules.init(const {}, 1);
    expect(s.rope, 0);
    expect(s.over, isFalse);
    expect(rules.toMove(s), isNull);
    expect(rules.turnModel, TurnModel.simultaneous);
    expect(rules.legalActions(s, Seat.b), [const PretahovanaAction.tap(Seat.b)]);
    expect(rules.init(const {}, 1).toJson(), rules.init(const {}, 99).toJson());
  });

  test('bad config is refused', () {
    expect(() => rules.init({'goal': 0}, 1), throwsArgumentError);
    expect(
      () => rules.init({
        'pull': [1],
      }, 1),
      throwsArgumentError,
    );
  });

  test('taps count up to the cap per window; the rope moves by the difference at its end', () {
    var s = rules.init(small, 1);
    s = tap(s, Seat.a, 5);
    expect(s.tapsA, 2);
    s = tap(s, Seat.b);
    s = rules.apply(s, const PretahovanaAction.tick(1));
    expect(s.rope, 0, reason: 'mid-window nothing moves');
    s = rules.apply(s, const PretahovanaAction.tick(1));
    expect(s.rope, 1);
    expect((s.tapsA, s.tapsB), (0, 0));
    expect((s.pullsA, s.pullsB), (2, 1));
  });

  test('pull strength per seat (handicap) multiplies counted taps', () {
    var s = rules.init({
      ...small,
      'pull': [1, 2],
    }, 1);
    s = window(s, 2, 2);
    expect(s.rope, -2);
    expect(s.pullsB, 4);
  });

  test('crossing the line wins at once; won event and three stars for A', () {
    var s = rules.init(small, 1);
    s = window(s, 2, 0);
    s = window(s, 2, 0);
    final prev = s;
    s = window(s, 2, 0);
    expect(s.rope, 6);
    expect(s.over, isTrue);
    expect(types(rules.events(prev, PretahovanaAction.tick(2), s)), [GameEventType.won]);
    final r = rules.result(s)!;
    expect(r.winner, Seat.a);
    expect(r.stars, 3);
    expect(() => rules.apply(s, const PretahovanaAction.tap(Seat.a)), throwsA(isA<IllegalAction>()));
    expect(rules.legalActions(s, Seat.a), isEmpty);
  });

  test('the rope never goes past a line', () {
    var s = rules.init({
      ...small,
      'pull': [5, 1],
    }, 1);
    s = window(s, 2, 0);
    expect(s.rope, 6);
  });

  test('nearWin once when the rope enters a seat\'s near zone', () {
    var s = rules.init(small, 1);
    s = window(s, 0, 2);
    final prev = s;
    s = window(s, 0, 1);
    expect(s.rope, -3);
    final e = rules.events(prev, const PretahovanaAction.tick(2), s);
    expect(types(e), [GameEventType.nearWin]);
    expect(e.single.seat, Seat.b);
    final again = window(s, 0, 0);
    expect(rules.events(s, const PretahovanaAction.tick(2), again), isEmpty);
  });

  test('comeback when a seat far behind takes the lead', () {
    var s = rules.init(small, 1);
    s = window(s, 0, 2);
    s = window(s, 0, 1);
    expect(s.worstA, 3);
    s = window(s, 2, 0);
    s = window(s, 1, 0);
    expect(s.rope, 0);
    final prev = s;
    s = window(s, 1, 0);
    final e = rules.events(prev, const PretahovanaAction.tick(2), s);
    expect(types(e), [GameEventType.comeback]);
    expect(e.first.seat, Seat.a);
    expect(s.worstA, 0);
  });

  test('time up: the closer side wins, the centre is a draw', () {
    var s = rules.init({...small, 'gameTicks': 4}, 1);
    s = window(s, 2, 1);
    s = window(s, 0, 0);
    expect(s.over, isTrue);
    expect(rules.result(s)!.winner, Seat.a);
    expect(rules.result(s)!.stars, 1);
    var d = rules.init({...small, 'gameTicks': 4}, 1);
    d = rules.apply(window(d, 1, 1), const PretahovanaAction.tick(5));
    expect(d.over, isTrue);
    expect(rules.result(d)!.winner, isNull);
    expect(rules.result(d)!.stars, 1);
  });

  test('the last window is settled even when the game length is not a multiple of it', () {
    var s = rules.init({...small, 'gameTicks': 3}, 1);
    s = window(s, 2, 0);
    s = tap(s, Seat.b, 2);
    s = rules.apply(s, const PretahovanaAction.tick(1));
    expect(s.over, isTrue);
    expect(s.rope, 0);
    expect(rules.result(s)!.winner, isNull);
  });

  test('timeout ends the game; B ahead means no stars', () {
    var s = window(rules.init(small, 1), 0, 2);
    s = rules.apply(s, const PretahovanaAction.timeout());
    expect(rules.result(s)!.winner, Seat.b);
    expect(rules.result(s)!.stars, 0);
    expect(rules.result(s)!.toJson()['rope'], -2);
  });

  test('a win on time far enough gives two stars', () {
    var s = rules.init({...small, 'starPct': 50}, 1);
    s = window(s, 2, 0);
    s = window(s, 1, 0);
    s = rules.apply(s, const PretahovanaAction.timeout());
    expect(rules.result(s)!.stars, 2);
  });

  test('AI taps for its own seat', () {
    final s = rules.init(const {}, 1);
    expect(rules.aiAction(s, Seat.b, 3, Prng(1)), const PretahovanaAction.tap(Seat.b));
  });

  test('JSON round trip of actions', () {
    for (final a in [
      const PretahovanaAction.tap(Seat.b),
      const PretahovanaAction.tick(3),
      const PretahovanaAction.timeout(),
    ]) {
      expect(rules.actionFromJson(rules.actionToJson(a)), a);
    }
    expect(rules.view(rules.init(const {}, 1), Seat.a), rules.stateToJson(rules.init(const {}, 1)));
  });

  test('rules.dart imports neither Flutter nor dart:ui', () {
    final src = File('lib/src/rules.dart').readAsStringSync();
    expect(src.contains('package:flutter'), isFalse);
    expect(src.contains('dart:ui'), isFalse);
  });
}
