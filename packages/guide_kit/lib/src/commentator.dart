import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'guide.dart';

/// The guide's comments (NAPROTI_PLAN 8.3, specs/guides.md): for a game event it picks a short line from the game's
/// own lines or the guide's pool, at most one line per `guides.comment_gap_s`, never while [silent] (a tutorial
/// runs) and never when [enabled] is off (the setting). The choice is deterministic from the seed.
///
/// Pure Dart: the caller passes the time in seconds and speaks the returned key.
class GuideCommentator {
  GuideCommentator({required this.guide, required this.tuning, required int seed, this.game, this.enabled = true})
    : _rng = Prng(seed ^ 0xC0DE);

  final Guide guide;
  final GameId? game;
  final TuningGuides tuning;

  /// The comments setting; off = the guide never comments.
  bool enabled;

  /// True while a tutorial runs: the guide teaches, it does not comment.
  bool silent = false;

  Prng _rng;
  double _last = double.negativeInfinity;
  final List<MessageKey> _recent = [];

  /// Events that are always worth a word (`guides.big_pct`); others use `guides.comment_pct`.
  static const big = {
    GameEventType.won,
    GameEventType.lost,
    GameEventType.draw,
    GameEventType.comeback,
    GameEventType.nearWin,
    GameEventType.streak,
  };

  /// A new round: the gap starts over, the lines said lately are kept.
  void reset(int seed) {
    _rng = Prng(seed ^ 0xC0DE);
    _last = double.negativeInfinity;
  }

  /// Whether a line may be said at [nowS].
  bool canSpeak(double nowS) => enabled && !silent && nowS - _last >= tuning.commentGapS;

  /// The labels of [e], most specific first: `rolled.special`, `won.a`, `won`. With [guideSeat] (solo) a game the
  /// guide won is commented as the player's loss.
  static List<String> labelsOf(GameEvent e, {Seat? guideSeat}) {
    final t = e.type == GameEventType.won && e.seat != null && e.seat == guideSeat ? 'lost' : e.type.name;
    return [
      if (e.detail.isNotEmpty) '${e.type.name}.${e.detail}',
      if (e.seat != null) '${e.type.name}.${e.seat!.id}',
      if (t != e.type.name) t,
      e.type.name,
    ];
  }

  /// A line for the most important of [events] (reaction priority, `content/reactions.yaml`), or null.
  MessageKey? onEvents(List<GameEvent> events, double nowS, {Seat? guideSeat}) {
    if (!canSpeak(nowS) || events.isEmpty) return null;
    final sorted = [...events]..sort((x, y) => _priority(y).compareTo(_priority(x)));
    final own = game == null ? const <String, List<MessageKey>>{} : (gameComments[game] ?? const {});
    final pool = guide.pool;
    for (final e in sorted) {
      final labels = labelsOf(e, guideSeat: guideSeat);
      final mine = _first(own, labels);
      final common = _first(pool, labels);
      if (mine.isEmpty && common.isEmpty) continue;
      final pct = big.contains(e.type) ? tuning.bigPct : tuning.commentPct;
      if (_rng.nextInt(100) >= pct) return null;
      final from = mine.isNotEmpty && (common.isEmpty || _rng.nextInt(100) < tuning.gameLinePct) ? mine : common;
      return _say(_pick(from), nowS);
    }
    return null;
  }

  /// An outside line (a game's own reaction line) under the same limit: [key] when it may be said now, else null.
  MessageKey? line(MessageKey key, double nowS) => canSpeak(nowS) ? _say(key, nowS) : null;

  MessageKey _say(MessageKey key, double nowS) {
    _last = nowS;
    _recent.add(key);
    while (_recent.length > tuning.recent) {
      _recent.removeAt(0);
    }
    return key;
  }

  MessageKey _pick(List<MessageKey> lines) {
    final fresh = [
      for (final k in lines)
        if (!_recent.contains(k)) k,
    ];
    // All said lately (a short list): at least never the same line twice in a row.
    final from = fresh.isNotEmpty
        ? fresh
        : lines.length > 1 && _recent.isNotEmpty
        ? [
            for (final k in lines)
              if (k != _recent.last) k,
          ]
        : lines;
    return from[_rng.nextInt(from.length)];
  }

  static List<MessageKey> _first(Map<String, List<MessageKey>> lines, List<String> labels) {
    for (final l in labels) {
      final v = lines[l];
      if (v != null && v.isNotEmpty) return v;
    }
    return const [];
  }

  static int _priority(GameEvent e) => reactionTable[e.type.name]?.priority ?? 4;
}
