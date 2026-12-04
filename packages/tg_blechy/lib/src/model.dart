import 'package:table_api/table_api.dart';

/// Blechy, specs/games/blechy.md version 1: config, state, action and result. Pure Dart: no Flutter here.
/// Millimetres in seat A coordinates: x from the left, y from seat A's edge; the bowl sits in the middle.

/// Integer square root (floor).
int isqrt(int n) {
  if (n <= 0) return 0;
  var x = n;
  var y = (x + 1) ~/ 2;
  while (y < x) {
    x = y;
    y = (x + n ~/ x) ~/ 2;
  }
  return x;
}

class BlechyConfig {
  const BlechyConfig({
    required this.widthMm,
    required this.lengthMm,
    required this.counterR,
    required this.bowlR,
    required this.startMm,
    required this.counters,
    required this.flicks,
    required this.refMm,
    required this.scatterA,
    required this.scatterB,
    required this.aiAimErr,
    required this.approachMm,
    required this.starMargins,
  });

  factory BlechyConfig.fromJson(Map<String, Object?> j) {
    List<int> ints(String k) => List.unmodifiable((j[k] as List).cast<int>());
    int i(String k) => j[k] as int;
    return BlechyConfig(
      widthMm: i('widthMm'),
      lengthMm: i('lengthMm'),
      counterR: i('counterR'),
      bowlR: i('bowlR'),
      startMm: i('startMm'),
      counters: i('counters'),
      flicks: i('flicks'),
      refMm: i('refMm'),
      scatterA: i('scatterA'),
      scatterB: i('scatterB'),
      aiAimErr: ints('aiAimErr'),
      approachMm: i('approachMm'),
      starMargins: ints('starMargins'),
    );
  }

  final int widthMm, lengthMm, counterR, bowlR, startMm, counters, flicks, refMm, scatterA, scatterB;
  final int approachMm;
  final List<int> aiAimErr, starMargins;

  int scatterOf(Seat s) => s == Seat.a ? scatterA : scatterB;
  int get midX => widthMm ~/ 2;
  int get midY => lengthMm ~/ 2;

  /// The start spot of [s]'s counters in hand.
  ({int x, int y}) start(Seat s) => (x: midX, y: s == Seat.a ? startMm : lengthMm - startMm);

  bool onField(int x, int y) => x >= counterR && x <= widthMm - counterR && y >= counterR && y <= lengthMm - counterR;
  int clampX(int x) => x.clamp(counterR, widthMm - counterR);
  int clampY(int y) => y.clamp(counterR, lengthMm - counterR);

  /// Squared distance of (x, y) from the bowl's middle.
  int bowlD2(int x, int y) => (x - midX) * (x - midX) + (y - midY) * (y - midY);

  /// The scatter (mm) of a flick of [d] mm by [s].
  int scatterFor(Seat s, int d) => scatterOf(s) * d ~/ refMm;

  Map<String, Object?> toJson() => {
    'widthMm': widthMm,
    'lengthMm': lengthMm,
    'counterR': counterR,
    'bowlR': bowlR,
    'startMm': startMm,
    'counters': counters,
    'flicks': flicks,
    'refMm': refMm,
    'scatterA': scatterA,
    'scatterB': scatterB,
    'aiAimErr': aiAimErr,
    'approachMm': approachMm,
    'starMargins': starMargins,
  };
}

enum CounterAt { hand, field, bowl }

class BlechyCounter {
  const BlechyCounter(this.at, this.x, this.y);

  final CounterAt at;
  final int x, y;

  Map<String, Object?> toJson() => {'at': at.name, 'x': x, 'y': y};

  @override
  bool operator ==(Object other) => other is BlechyCounter && other.at == at && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(at, x, y);
}

class BlechyState {
  const BlechyState({
    required this.config,
    required this.a,
    required this.b,
    required this.turn,
    required this.usedA,
    required this.usedB,
    required this.over,
    required this.rng,
  });

  final BlechyConfig config;
  final List<BlechyCounter> a, b;
  final Seat turn;
  final int usedA, usedB;
  final bool over;
  final int rng;

  List<BlechyCounter> of(Seat s) => s == Seat.a ? a : b;
  int usedOf(Seat s) => s == Seat.a ? usedA : usedB;
  int flicksLeft(Seat s) => config.flicks - usedOf(s);
  int potted(Seat s) => of(s).where((c) => c.at == CounterAt.bowl).length;

  /// Global id of [s]'s counter [i] in events: A 0.., B counters + i.
  int idOf(Seat s, int i) => s == Seat.a ? i : config.counters + i;

  /// The counters [s] may flick, ascending: every one on the field and the first one in hand.
  List<int> flickable(Seat s) {
    final out = <int>[];
    var hand = false;
    final cs = of(s);
    for (var i = 0; i < cs.length; i++) {
      if (cs[i].at == CounterAt.field) out.add(i);
      if (cs[i].at == CounterAt.hand && !hand) {
        hand = true;
        out.add(i);
      }
    }
    return out;
  }

  Map<String, Object?> toJson() => {
    'turn': turn.id,
    'a': [for (final c in a) c.toJson()],
    'b': [for (final c in b) c.toJson()],
    'usedA': usedA,
    'usedB': usedB,
    'over': over,
    'rng': rng,
  };
}

/// `{by: a|b, piece, x, y}` (flick counter `piece` towards (x, y)) or `{by: timeout}`.
class BlechyAction {
  const BlechyAction(Seat this.by, this.piece, this.x, this.y);
  const BlechyAction.timeout() : by = null, piece = -1, x = 0, y = 0;

  /// Null for timeout.
  final Seat? by;
  final int piece, x, y;

  Map<String, Object?> toJson() => by == null ? {'by': 'timeout'} : {'by': by!.id, 'piece': piece, 'x': x, 'y': y};

  @override
  bool operator ==(Object other) =>
      other is BlechyAction && other.by == by && other.piece == piece && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(by, piece, x, y);

  @override
  String toString() => toJson().toString();
}

class BlechyResult extends TableResult {
  BlechyResult(this.scoreA, this.scoreB, this.starMargins);

  @override
  final int scoreA, scoreB;
  final List<int> starMargins;

  @override
  Seat? get winner => scoreA > scoreB
      ? Seat.a
      : scoreB > scoreA
      ? Seat.b
      : null;

  @override
  int get stars {
    final margin = scoreA - scoreB;
    for (var i = 0; i < starMargins.length && i < 3; i++) {
      if (margin >= starMargins[i]) return 3 - i;
    }
    return 0;
  }

  @override
  Map<String, Object?> toJson() => baseJson();
}
