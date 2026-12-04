import 'package:rules_core/rules_core.dart';

/// The two seats at the table (specs/README.md). A sits at the bottom edge, B at the top.
/// Rules compute in seat A coordinates; only `SeatTransform` in table_kit turns things for B.
enum Seat {
  a,
  b;

  Seat get other => this == a ? b : a;

  /// The id used in JSON (`"a"`, `"b"`).
  String get id => name;

  static Seat fromId(String id) => switch (id) {
    'a' => a,
    'b' => b,
    _ => throw FormatException('seat: unknown id $id'),
  };
}

enum TurnModel { turns, simultaneous, realtime }

/// Why the guide recommends a move (NAPROTI_PLAN 8.2); the message key is `hint.<name>`.
enum HintReason { capture, block, threat, safe, develop, score, risk, generic }

/// What happened in one move (NAPROTI_PLAN 6.2). Derived from states only and covered by vectors.
enum GameEventType {
  moved,
  captured,
  promoted,
  blocked,
  threatened,
  scored,
  missed,
  rolled,
  matched,
  mismatched,
  bluffCalled,
  streak,
  comeback,
  nearWin,
  turnPassed,
  idle,
  won,
  lost,
  draw,
}

class GameEvent {
  const GameEvent(this.type, {this.seat, this.pieces = const [], this.cells = const [], this.detail = ''});

  final GameEventType type;

  /// The seat that caused the event; null for neutral events (draw, idle).
  final Seat? seat;

  /// Ids of the pieces involved (game-specific; for board games the start square).
  final List<int> pieces;

  /// Cells involved, in seat A coordinates.
  final List<int> cells;

  /// Variant of the event, e.g. `high`, `low`, `special` for rolled.
  final String detail;

  Map<String, Object?> toJson() => {
    'type': type.name,
    if (seat != null) 'seat': seat!.id,
    if (pieces.isNotEmpty) 'pieces': pieces,
    if (cells.isNotEmpty) 'cells': cells,
    if (detail.isNotEmpty) 'detail': detail,
  };

  @override
  String toString() => toJson().toString();
}

/// The result every game reports (specs/README.md "Výsledek").
abstract class TableResult {
  /// [Seat.a], [Seat.b] or null for a draw.
  Seat? get winner;
  int get scoreA;
  int get scoreB;

  /// 0–3 for seat A; shown only in solo.
  int get stars;

  Map<String, Object?> toJson();

  /// The common fields as JSON; games add their own.
  Map<String, Object?> baseJson() => {
    'winner': winner?.id ?? 'draw',
    'score': {'a': scoreA, 'b': scoreB},
    'stars': stars,
  };
}

/// Contract v2: two equal seats instead of player vs AI (specs/README.md).
/// States are immutable values; `apply` returns a new one and throws [IllegalAction] on bad input.
abstract class TableRules<S, A, R extends TableResult> {
  String get id;
  int get specVersion;
  TurnModel get turnModel;

  S init(Map<String, Object?> config, int seed);

  /// The seat to move; null for simultaneous and realtime games and after the end.
  Seat? toMove(S s);
  List<A> legalActions(S s, Seat seat);
  S apply(S s, A action);

  /// Decides with the seat's own stream [ai] (see [seatAiPrng]); never with the state's rng.
  A aiAction(S s, Seat seat, int level, Prng ai);

  /// Null while the game runs.
  R? result(S s);
  List<GameEvent> events(S prev, A action, S next);

  /// The state without the other seat's hidden information; [seat] null = public view.
  Map<String, Object?> view(S s, Seat? seat);
  HintReason explain(S s, A action) => HintReason.generic;

  /// True when [seat] may play [action] in [s]. Default: the action is in [legalActions]. Games with continuous
  /// actions (aim and power of TF games) list only a sample in [legalActions] and override this.
  bool isLegal(S s, Seat seat, A action) {
    final json = canonical(actionToJson(action));
    return legalActions(s, seat).any((a) => canonical(actionToJson(a)) == json);
  }

  A actionFromJson(Map<String, Object?> json);
  Map<String, Object?> actionToJson(A action);
  Map<String, Object?> stateToJson(S s);
}

/// The AI stream of a seat, one per game. B keeps GTT's constant so GTT vectors replay unchanged.
Prng seatAiPrng(int seed, Seat seat) => Prng((seed ^ (seat == Seat.b ? 0x5BD1E995 : 0x9E3779B9)) & 0xFFFFFFFF);
