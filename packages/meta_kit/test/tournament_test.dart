import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:test/test.dart';

void main() {
  final t = defaultTuning.meta;
  final board = [
    for (final g in gameCatalog.values)
      if (g.engine == EngineId.board) g.id,
  ];

  test('draws different games from the chosen kinds, the same for the same seed', () {
    for (final n in t.tournamentLengths) {
      final a = Tournament.draw(seed: 7, pool: board, length: n, tuning: t);
      expect(a.games, hasLength(n));
      expect(a.games.toSet(), hasLength(n));
      expect(a.games.every(board.contains), isTrue);
      expect(Tournament.draw(seed: 7, pool: board, length: n, tuning: t).games, a.games);
    }
    expect(
      Tournament.draw(seed: 8, pool: board, length: 5, tuning: t).games,
      isNot(Tournament.draw(seed: 7, pool: board, length: 5, tuning: t).games),
    );
    expect(Tournament.draw(seed: 1, pool: [GameId.dama, GameId.mlyn], length: 5, tuning: t).games, hasLength(2));
  });

  test('points, rematches and the champion', () {
    final s = Tournament.draw(seed: 3, pool: board, length: 3, tuning: t);
    expect(s.current, s.games[0]);
    s.record('a');
    s.record('draw');
    expect(s.champion, isNull);
    s.record('b');
    expect(s.over, isTrue);
    s.record('b'); // a rematch after the last game counts nothing
    expect(s.points('a'), t.pointsWin + t.pointsDraw);
    expect(s.points('b'), t.pointsWin + t.pointsDraw);
    expect(s.champion, isNull, reason: 'a tie: both share the cup');

    final w = Tournament.draw(seed: 3, pool: board, length: 3, tuning: t)
      ..record('b')
      ..record('b')
      ..record('a');
    expect(w.champion, 'b');
    expect(() => w.record('x'), returnsNormally, reason: 'over: ignored');
    expect(() => Tournament.draw(seed: 3, pool: board, length: 3, tuning: t).record('x'), throwsArgumentError);
  });
}
