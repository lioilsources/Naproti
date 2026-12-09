import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:test/test.dart';

void main() {
  final t = defaultTuning.meta.gate;

  test('tasks stay within the factors and depend on the seed', () {
    final g = ParentalGate(tuning: t, seed: 5);
    for (var i = 0; i < 50; i++) {
      expect(g.task.a, inInclusiveRange(t.factorMin, t.factorMax));
      expect(g.task.b, inInclusiveRange(t.factorMin, t.factorMax));
      g.submit(-1);
      if (g.waiting) break;
    }
    expect(ParentalGate(tuning: t, seed: 5).task.answer, ParentalGate(tuning: t, seed: 5).task.answer);
  });

  test('the right answer opens; wrong ones lead to a wait, then full tries again', () {
    var now = DateTime(2026, 12, 9, 10);
    final g = ParentalGate(tuning: t, seed: 9, now: () => now);
    expect(g.submit(g.task.answer), isTrue);
    for (var i = 0; i < t.attempts; i++) {
      expect(g.waiting, isFalse);
      expect(g.submit(g.task.answer + 1), isFalse);
    }
    expect(g.waiting, isTrue);
    expect(g.submit(g.task.answer), isFalse, reason: 'no answer counts while waiting');
    now = now.add(Duration(seconds: t.cooldownS));
    expect(g.waiting, isFalse);
    expect(g.submit(g.task.answer), isTrue);
    for (var i = 0; i < t.attempts; i++) {
      g.submit(g.task.answer + 1);
    }
    expect(g.waiting, isTrue);
    g.endWait();
    expect(g.waiting, isFalse);
  });
}
