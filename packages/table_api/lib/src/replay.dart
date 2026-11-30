import 'contract.dart';

/// One replayed case: the state after each step, the events of each step and the result.
typedef Replay = ({
  List<Map<String, Object?>> states,
  List<List<Map<String, Object?>>> events,
  Map<String, Object?>? result,
});

/// True when a step action is an AI placeholder `{by: a|b, level: L}` (no other fields).
bool isAiStep(Map<String, Object?> a) =>
    (a['by'] == 'a' || a['by'] == 'b') && a.containsKey('level') && a.keys.every((k) => k == 'by' || k == 'level');

/// Replays a vector case (specs/README.md "Vektory"). AI steps are decided by `aiAction` with the
/// seat's own stream, so the vector also guards the AI. `clock` and `timeout` actions go to apply.
Replay replayTable<S, A, R extends TableResult>(TableRules<S, A, R> rules, Map<String, Object?> testCase) {
  final seed = testCase['seed'] as int;
  final ai = {for (final s in Seat.values) s: seatAiPrng(seed, s)};
  var s = rules.init((testCase['config'] as Map).cast<String, Object?>(), seed);
  final states = <Map<String, Object?>>[];
  final events = <List<Map<String, Object?>>>[];
  for (final step in (testCase['steps'] as List).cast<Map<String, Object?>>()) {
    final a = (step['action'] as Map).cast<String, Object?>();
    final A action;
    if (isAiStep(a)) {
      final seat = Seat.fromId(a['by'] as String);
      action = rules.aiAction(s, seat, a['level'] as int, ai[seat]!);
    } else {
      action = rules.actionFromJson(a);
    }
    final next = rules.apply(s, action);
    events.add([for (final e in rules.events(s, action, next)) e.toJson()]);
    s = next;
    states.add(rules.stateToJson(s));
  }
  final r = rules.result(s);
  return (states: states, events: events, result: r?.toJson());
}
