import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_halma/tg_halma.dart';

void main() {
  test('vectors/halma.json', () => expect(checkTableVectors(HalmaRules()), isEmpty));
}
