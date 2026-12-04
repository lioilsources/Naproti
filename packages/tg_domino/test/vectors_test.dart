import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_domino/tg_domino.dart';

void main() {
  test('vectors/domino.json', () => expect(checkTableVectors(DominoRules()), isEmpty));
}
