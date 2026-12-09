import 'package:rules_core/rules_core.dart';
import 'package:shared_gen/shared_gen.dart';

/// A tournament series (specs/meta.md, Turnaj): [games] drawn without repeats, points for wins and draws, a
/// shared ceremony at the end. Lives only until the ceremony; nothing is saved.
class Tournament {
  Tournament._(this.games, this.pointsWin, this.pointsDraw) : results = List.filled(games.length, null);

  /// Draws [length] different games from [pool] with the PRNG of specs/prng.md and [seed]; fewer when the pool
  /// is smaller. The pool order is the catalog order, so the same seed gives the same series.
  factory Tournament.draw({
    required int seed,
    required Iterable<GameId> pool,
    required int length,
    required TuningMeta tuning,
  }) {
    final all = [
      for (final g in GameId.values)
        if (pool.contains(g)) g,
    ];
    final drawn = Prng(seed).shuffle(all).take(length).toList();
    return Tournament._(List.unmodifiable(drawn), tuning.pointsWin, tuning.pointsDraw);
  }

  final List<GameId> games;
  final int pointsWin, pointsDraw;

  /// Per game the physical winner `a`, `b`, `draw`, or null while not played.
  final List<String?> results;

  /// Index of the game to play next; [games.length] when over.
  int get index {
    final i = results.indexOf(null);
    return i < 0 ? results.length : i;
  }

  bool get over => index >= games.length;
  GameId? get current => over ? null : games[index];

  /// The result of the current game; a rematch of a game already counted changes nothing.
  void record(String winner) {
    if (over) return;
    if (winner != 'a' && winner != 'b' && winner != 'draw') throw ArgumentError.value(winner, 'winner');
    results[index] = winner;
  }

  int points(String seat) => results.fold(
    0,
    (sum, r) =>
        sum +
        (r == seat
            ? pointsWin
            : r == 'draw'
            ? pointsDraw
            : 0),
  );

  /// The seat with more points once over; null while running or for a tie.
  String? get champion {
    if (!over) return null;
    final a = points('a'), b = points('b');
    return a == b ? null : (a > b ? 'a' : 'b');
  }
}
