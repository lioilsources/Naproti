import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_ovecky/tg_ovecky.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/ovecky/tutorial.yaml works on the real rules', () {
    final rules = OveckyRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('ovecky', tutorials['ovecky']!, OveckyTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the last step closes the wolf in: the sheep win', () {
    final rules = OveckyRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['ovecky']!, OveckyTutorial(rules, s0.config), s0);
    while (run.index < run.script.steps.length - 1) {
      run.next();
    }
    expect(run.tryMove(const OveckyAction(Seat.a, 21, 12)), isFalse); // legal, but leaves the wolf a way out
    expect(run.tryMove(const OveckyAction(Seat.a, 21, 14)), isTrue);
    expect(run.state.winner, Seat.a);
  });
}
