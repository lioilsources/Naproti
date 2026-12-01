import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';

/// A counting game: the state is a number, a move adds 1 or 2.
class _Count implements TutorialAdapter<int, int> {
  @override
  int setup(Map<String, Object> setup) => setup['at'] as int;
  @override
  int demo(Map<String, Object> demo, int s) => demo['add'] as int;
  @override
  bool matches(Map<String, Object> expect, int action, int s) => s + action == expect['reach'];
  @override
  List<int> legal(int s) => const [1, 2];
  @override
  int apply(int s, int action) => s + action;
}

const _ok = TutorialScript('sova', [
  TutorialStep(say: MessageKey.oveckyT1, setup: {'at': 0}, demo: {'add': 1}),
  TutorialStep(say: MessageKey.oveckyT2, expect: {'reach': 3}),
  TutorialStep(say: MessageKey.oveckyT3, setup: {'at': 10}, expect: {'reach': 11}),
]);

void main() {
  test('a run shows, waits for the right move, ignores wrong ones', () {
    final run = TutorialRun(_ok, _Count(), 0);
    expect(run.hasDemo, isTrue);
    run.playDemo();
    expect(run.state, 1);
    run.next();
    expect(run.waitsForPlayer, isTrue);
    expect(run.tryMove(1), isFalse); // 1 + 1 ≠ 3
    expect(run.state, 1);
    expect(run.tryMove(2), isTrue);
    run.next();
    expect(run.state, 10); // setup of step 3
    run.next();
    expect(run.done, isTrue);
  });

  test('checkTutorial passes a good script and names a step no legal move can fulfil', () {
    expect(checkTutorial('ok', _ok, _Count(), 0), isEmpty);
    const bad = TutorialScript('sova', [
      TutorialStep(say: MessageKey.oveckyT1, setup: {'at': 0}, demo: {'add': 5}),
      TutorialStep(say: MessageKey.oveckyT2, expect: {'reach': 9}),
      TutorialStep(say: MessageKey.oveckyT3),
    ]);
    final errors = checkTutorial('bad', bad, _Count(), 0);
    expect(errors, hasLength(2));
    expect(errors.first, contains('step 1: demo'));
    expect(errors.last, contains('step 2: no legal move'));
  });

  test('every generated tutorial has 3–6 steps', () {
    for (final e in tutorials.entries) {
      expect(e.value.steps.length, inInclusiveRange(3, 6), reason: e.key);
    }
  });
}
