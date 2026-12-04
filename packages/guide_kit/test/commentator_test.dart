import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

GuideCommentator _c({GameId? game = GameId.ovecky, int seed = 7, bool enabled = true}) => GuideCommentator(
  guide: game == null ? const Guide(GuideId.sova) : Guide.forGame(game),
  game: game,
  tuning: defaultTuning.guides,
  seed: seed,
  enabled: enabled,
);

const _won = [GameEvent(GameEventType.won, seat: Seat.a)];

void main() {
  final gap = defaultTuning.guides.commentGapS;

  test('at most one line per comment gap', () {
    final c = _c();
    expect(c.onEvents(_won, 0), isNotNull);
    expect(c.onEvents(_won, gap - 0.1), isNull);
    expect(c.onEvents(_won, gap), isNotNull);
    expect(c.line(MessageKey.guideCapture, gap + 1), isNull, reason: 'outside lines share the gap');
    expect(c.line(MessageKey.guideCapture, 2 * gap), MessageKey.guideCapture);
  });

  test('never during a tutorial, never with the setting off', () {
    final c = _c()..silent = true;
    expect(c.onEvents(_won, 0), isNull);
    expect(c.line(MessageKey.guideCapture, 0), isNull);
    c.silent = false;
    expect(c.onEvents(_won, 1), isNotNull);
    expect(_c(enabled: false).onEvents(_won, 0), isNull);
  });

  test('the same seed says the same lines; events without lines stay quiet', () {
    List<MessageKey?> run(int seed) {
      final c = _c(seed: seed);
      return [for (var i = 0; i < 12; i++) c.onEvents(_won, i * gap)];
    }

    expect(run(3), run(3));
    expect(run(3).whereType<MessageKey>(), hasLength(12), reason: 'won is a big event');
    final c = _c();
    expect(c.onEvents(const [GameEvent(GameEventType.turnPassed, seat: Seat.a)], 0), isNull);
    expect(c.onEvents(const [], 0), isNull);
  });

  test('lines come from the game and the pool, the most specific label first, not repeated lately', () {
    final own = gameComments[GameId.ovecky]!['won.a']!;
    final pool = guidePools[GuideId.sova]!['won']!;
    final said = <MessageKey>[];
    final c = _c(seed: 11);
    for (var i = 0; i < 40; i++) {
      said.add(c.onEvents(_won, i * gap)!);
    }
    expect(said.every((k) => own.contains(k) || pool.contains(k)), isTrue);
    expect(said.any(own.contains), isTrue);
    expect(said.any(pool.contains), isTrue);
    for (var i = 1; i < said.length; i++) {
      expect(said[i], isNot(said[i - 1]));
    }
  });

  test('the most important event is commented: a win over a move', () {
    final c = _c(game: GameId.dama);
    final k = c.onEvents(const [
      GameEvent(GameEventType.moved, seat: Seat.a),
      GameEvent(GameEventType.won, seat: Seat.a),
    ], 0);
    expect(guidePools[GuideId.sova]!['won'], contains(k));
  });

  test('in solo a game the guide wins is the player\'s loss', () {
    expect(GuideCommentator.labelsOf(const GameEvent(GameEventType.won, seat: Seat.b), guideSeat: Seat.b), [
      'won.b',
      'lost',
      'won',
    ]);
    final c = _c(game: GameId.dama);
    final k = c.onEvents(const [GameEvent(GameEventType.won, seat: Seat.b)], 0, guideSeat: Seat.b);
    expect(guidePools[GuideId.sova]!['lost'], contains(k));
    expect(GuideCommentator.labelsOf(const GameEvent(GameEventType.rolled, seat: Seat.a, detail: 'special')), [
      'rolled.special',
      'rolled.a',
      'rolled',
    ]);
  });

  test('a die guide comments a special roll from its own pool', () {
    final c = _c(game: GameId.kostky);
    final k = c.onEvents(const [GameEvent(GameEventType.rolled, seat: Seat.a, detail: 'special')], 0);
    // An ordinary event: either a line of the special-roll pool or nothing (comment_pct).
    if (k != null) expect(guidePools[GuideId.zajic]!['rolled.special'], contains(k));
  });
}
