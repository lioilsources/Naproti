import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

/// What one figure does now (NAPROTI_PLAN 7.3).
class Cue {
  const Cue(this.figure, {this.clip = '', this.bubble = '', this.then = '', this.babble = false});

  final Object figure;
  final String clip, bubble, then;
  final bool babble;

  @override
  String toString() => 'Cue($figure, clip: $clip, bubble: $bubble, then: $then)';
}

/// The director's answer for one move: figure cues, sounds and at most one guide line.
class Direction {
  const Direction({this.cues = const [], this.sfx = const [], this.guideLine});

  final List<Cue> cues;
  final List<String> sfx;
  final String? guideLine;

  bool get isEmpty => cues.isEmpty && sfx.isEmpty && guideLine == null;
}

/// Roles in casting order: the main figures before their teams, the guide last.
const _roleOrder = ['actor', 'victim', 'team_of_actor', 'team_of_victim', 'pair_adjacent', 'guide'];

/// Who plays a role of an event: figure ids for `actor`, `victim`, `team_of_actor`, `team_of_victim`.
typedef RoleCast = Map<String, List<Object>>;

/// The reaction director (NAPROTI_PLAN 7.3): picks from `content/reactions.yaml` who plays what for the events
/// of a move. Rules: higher priority first and one clip per figure per move; at most one bubble per side at once
/// and [TuningFigures.bubbleGapS] between bubbles of a side; `max` figures per role; the guide speaks with
/// `chance` and at most once per [TuningFigures.guideLineGapS]; after a quiet spell two neighbours chat.
/// Reactions never block input: the game only draws them.
class Director {
  Director({required this.prng, required this.tuning, required this.teamOf, this.table = reactionTable});

  final Prng prng;
  final TuningFigures tuning;

  /// The side (0 = A team, 1 = B team) of a figure; null for neutral figures (no bubble limit).
  final int? Function(Object figure) teamOf;
  final Map<String, ReactionRow> table;

  final Map<int?, double> _lastBubble = {};
  double _lastLine = -1e9;
  double _lastActivity = 0;
  double _idleAt = double.infinity;

  /// Reactions to the events of one move at time [now] (seconds); [cast] names the figures of each role.
  Direction react(List<GameEvent> events, double now, RoleCast Function(GameEvent e) cast) {
    touch(now);
    final rows = [
      for (final e in events)
        if (table[e.type.name] != null) (e, table[e.type.name]!),
    ]..sort((a, b) => b.$2.priority.compareTo(a.$2.priority));
    final cues = <Cue>[];
    final sfx = <String>[];
    final busy = <Object>{};
    final bubbleSides = <int?>{};
    String? line;
    for (final (e, row) in rows) {
      final roles = cast(e);
      for (final role in _roleOrder) {
        final spec = row.roles[role];
        if (spec == null) continue;
        if (role == 'guide') {
          if (spec.line.isNotEmpty && line == null && now - _lastLine >= tuning.guideLineGapS) {
            if (prng.nextInt(100) < spec.chance) {
              line = spec.line;
              _lastLine = now;
            }
          }
          continue;
        }
        // A figure already cast in this move (the actor among its team) is not picked again.
        var figures = [...?roles[role]]..removeWhere(busy.contains);
        if (spec.max > 0 && figures.length > spec.max) {
          prng.shuffle(figures);
          figures = figures.sublist(0, spec.max);
        }
        for (final f in figures) {
          if (!busy.add(f)) continue;
          var bubble = spec.bubble;
          if (bubble.isNotEmpty) {
            final side = teamOf(f);
            final free =
                side == null || (!bubbleSides.contains(side) && now - (_lastBubble[side] ?? -1e9) >= tuning.bubbleGapS);
            if (free) {
              bubbleSides.add(side);
              _lastBubble[side] = now;
            } else {
              bubble = '';
            }
          }
          if (spec.clip.isEmpty && bubble.isEmpty && spec.then.isEmpty) continue;
          cues.add(Cue(f, clip: spec.clip, bubble: bubble, then: spec.then, babble: spec.babble));
        }
        if (spec.sfx.isNotEmpty && !sfx.contains(spec.sfx)) sfx.add(spec.sfx);
      }
    }
    return Direction(cues: cues, sfx: sfx, guideLine: line);
  }

  /// Any activity (a move, a touch) postpones the idle chat.
  void touch(double now) {
    _lastActivity = now;
    final span = tuning.idleMaxS - tuning.idleMinS;
    _idleAt = now + tuning.idleMinS + (span <= 0 ? 0 : prng.nextInt((span * 1000).round() + 1) / 1000);
  }

  /// Called every frame: after a quiet spell, one of [pairs] (neighbouring figures) chats (`idle` row).
  Direction? idle(double now, List<(Object, Object)> pairs) {
    if (_idleAt == double.infinity) touch(now);
    if (now < _idleAt || pairs.isEmpty) return null;
    final row = table['idle'];
    touch(now);
    final spec = row?.roles['pair_adjacent'];
    if (spec == null) return null;
    final (x, y) = pairs[prng.nextInt(pairs.length)];
    final bubbles = spec.bubbles.isEmpty ? [spec.bubble] : spec.bubbles;
    String pick() => bubbles[prng.nextInt(bubbles.length)];
    final cues = <Cue>[];
    for (final f in [x, y]) {
      final side = teamOf(f);
      final free = now - (_lastBubble[side] ?? -1e9) >= tuning.bubbleGapS;
      final b = free ? pick() : '';
      if (b.isNotEmpty) _lastBubble[side] = now;
      cues.add(Cue(f, clip: spec.clip, bubble: b, babble: spec.babble));
    }
    return Direction(cues: cues);
  }

  /// Seconds since the last activity.
  double quietFor(double now) => now - _lastActivity;
}

/// The cues a game is playing now, keyed by its figure ids; dresses [FigureInstance]s every frame.
class StageCues {
  StageCues({required this.bubbleS});

  /// How long a bubble stays (`figures.bubble_s`).
  final double bubbleS;
  final Map<Object, ({String clip, double t0})> _clips = {};
  final Map<Object, ({String bubble, double t0})> _bubbles = {};

  static const _loops = {'talk', 'sleep'};
  static const _loopS = 2.0;

  void apply(Direction d, double now) {
    for (final c in d.cues) {
      if (c.clip.isNotEmpty) _clips[c.figure] = (clip: c.clip, t0: now);
      if (c.bubble.isNotEmpty) _bubbles[c.figure] = (bubble: c.bubble, t0: now);
    }
  }

  /// A figure moved from [from] to [to] (ids that are board cells).
  void move(Object from, Object to) {
    final c = _clips.remove(from);
    if (c != null) _clips[to] = c;
    final b = _bubbles.remove(from);
    if (b != null) _bubbles[to] = b;
  }

  void clear() {
    _clips.clear();
    _bubbles.clear();
  }

  /// The clip and bubble of figure [id] at [now] (expired ones are dropped).
  ({String clip, double clipT, String bubble, double bubbleT}) at(Object id, double now) {
    var clip = '', clipT = 0.0, bubble = '', bubbleT = 0.0;
    final c = _clips[id];
    if (c != null) {
      final t = now - c.t0;
      if (t > (_loops.contains(c.clip) ? _loopS : 1.6)) {
        _clips.remove(id);
      } else {
        clip = c.clip;
        clipT = t;
      }
    }
    final b = _bubbles[id];
    if (b != null) {
      final t = now - b.t0;
      if (t > bubbleS) {
        _bubbles.remove(id);
      } else {
        bubble = b.bubble;
        bubbleT = t;
      }
    }
    return (clip: clip, clipT: clipT, bubble: bubble, bubbleT: bubbleT);
  }
}
