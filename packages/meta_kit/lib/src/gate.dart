import 'package:rules_core/rules_core.dart';
import 'package:shared_gen/shared_gen.dart';

/// One task of the parental gate (specs/meta.md, Rodičovská brána): [a] times [b], shown with the numbers
/// written as words so a child who cannot read well cannot answer it.
class GateTask {
  const GateTask(this.a, this.b);

  final int a, b;
  int get answer => a * b;
}

/// The parental gate's logic: tasks from the PRNG of specs/prng.md, a number of tries, then a wait.
/// [now] is injected so tests control the clock.
class ParentalGate {
  ParentalGate({required this.tuning, required int seed, DateTime Function()? now})
    : _prng = Prng(seed),
      _now = now ?? DateTime.now,
      _left = tuning.attempts {
    task = _draw();
  }

  final TuningMetaGate tuning;
  final Prng _prng;
  final DateTime Function() _now;
  int _left;
  DateTime? _until;
  late GateTask task;

  GateTask _draw() {
    final span = tuning.factorMax - tuning.factorMin + 1;
    return GateTask(tuning.factorMin + _prng.nextInt(span), tuning.factorMin + _prng.nextInt(span));
  }

  /// True while the gate waits after too many wrong answers; then it starts over with full tries.
  bool get waiting {
    final until = _until;
    if (until == null) return false;
    if (_now().isBefore(until)) return true;
    _until = null;
    _left = tuning.attempts;
    return false;
  }

  /// Ends the wait early: the screen's own timer calls it when the wait is over.
  void endWait() {
    _until = null;
    _left = tuning.attempts;
  }

  /// Checks [answer]; a wrong one draws a new task and may start the wait. Always false while waiting.
  bool submit(int answer) {
    if (waiting) return false;
    if (answer == task.answer) return true;
    task = _draw();
    if (--_left <= 0) _until = _now().add(Duration(seconds: tuning.cooldownS));
    return false;
  }
}
