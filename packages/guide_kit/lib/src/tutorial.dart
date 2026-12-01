import 'package:shared_gen/shared_gen.dart';

/// How a game reads its tutorial maps (`content/games/<id>/tutorial.yaml`): position, demo move, expected move.
abstract class TutorialAdapter<S, A> {
  /// The position of a step's `setup`.
  S setup(Map<String, Object> setup);

  /// The move of a step's `demo`.
  A demo(Map<String, Object> demo, S s);

  /// Whether [action] fulfils a step's `expect`.
  bool matches(Map<String, Object> expect, A action, S s);

  /// Legal moves of the seat to move.
  List<A> legal(S s);

  S apply(S s, A action);
}

/// A tutorial in progress (8.1): show, try, praise. A wrong try changes nothing.
class TutorialRun<S, A> {
  TutorialRun(this.script, this.adapter, S initial) : state = initial {
    _enter();
  }

  final TutorialScript script;
  final TutorialAdapter<S, A> adapter;
  S state;
  int index = 0;

  bool get done => index >= script.steps.length;
  TutorialStep get step => script.steps[index];
  bool get waitsForPlayer => !done && step.expect.isNotEmpty;
  bool get hasDemo => !done && step.demo.isNotEmpty;

  void _enter() {
    if (done) return;
    if (step.setup.isNotEmpty) state = adapter.setup(step.setup);
  }

  /// Plays the guide's demo move of this step and returns it.
  A playDemo() {
    final a = adapter.demo(step.demo, state);
    state = adapter.apply(state, a);
    return a;
  }

  /// The player's move: applied and true when it is what the step expects, otherwise ignored.
  bool tryMove(A action) {
    if (!waitsForPlayer || !adapter.matches(step.expect, action, state)) return false;
    if (!adapter.legal(state).contains(action)) return false;
    state = adapter.apply(state, action);
    return true;
  }

  /// Moves on to the next step.
  void next() {
    index++;
    _enter();
  }
}

/// Plays a tutorial without UI (NAPROTI_PLAN 14): every demo must be legal and every expect must be met by
/// some legal move. Returns the problems, empty when the tutorial works.
List<String> checkTutorial<S, A>(String id, TutorialScript script, TutorialAdapter<S, A> adapter, S initial) {
  final errors = <String>[];
  final run = TutorialRun(script, adapter, initial);
  while (!run.done) {
    final n = run.index + 1;
    if (run.hasDemo) {
      final a = adapter.demo(run.step.demo, run.state);
      if (!adapter.legal(run.state).contains(a)) {
        errors.add('$id step $n: demo ${run.step.demo} is not legal');
      } else {
        run.playDemo();
      }
    }
    if (run.waitsForPlayer) {
      final ok = adapter.legal(run.state).where((a) => adapter.matches(run.step.expect, a, run.state)).toList();
      if (ok.isEmpty) {
        errors.add('$id step $n: no legal move fulfils ${run.step.expect}');
      } else if (!run.tryMove(ok.first)) {
        errors.add('$id step $n: the matching move was refused');
      }
    }
    run.next();
  }
  if (script.steps.length < 3 || script.steps.length > 6) errors.add('$id: 3–6 steps, has ${script.steps.length}');
  return errors;
}

/// The message of a guide comment line from the reaction table (8.3): `capture` → `guide_capture`.
MessageKey? guideLineKey(String line) {
  final name = 'guide${line[0].toUpperCase()}${line.substring(1)}';
  for (final k in MessageKey.values) {
    if (k.name == name) return k;
  }
  return null;
}
