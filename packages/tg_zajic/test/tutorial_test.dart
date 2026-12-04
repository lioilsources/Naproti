import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_zajic/tg_zajic.dart';

void main() {
  // NAPROTI_PLAN 14: the tutorial runs without UI and every expect can be met by a legal move.
  test('content/games/zajic/tutorial.yaml works on the real rules', () {
    final rules = ZajicRules();
    final s0 = rules.init(const {}, 1);
    expect(checkTutorial('zajic', tutorials['zajic']!, ZajicTutorial(rules, s0.config), s0), isEmpty);
  });

  test('the last step closes the hare in: the hounds win', () {
    final rules = ZajicRules();
    final s0 = rules.init(const {}, 1);
    final run = TutorialRun(tutorials['zajic']!, ZajicTutorial(rules, s0.config), s0);
    while (run.index < run.script.steps.length - 1) {
      run.next();
    }
    expect(run.tryMove(const ZajicAction(Seat.a, 1, 2)), isFalse); // legal, but opens 1 for the hare
    expect(run.tryMove(const ZajicAction(Seat.a, 5, 2)), isTrue);
    expect(run.state.winner, Seat.a);
  });
}
