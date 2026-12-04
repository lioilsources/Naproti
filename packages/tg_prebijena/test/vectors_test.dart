import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_prebijena/tg_prebijena.dart';

void main() {
  test('vectors/prebijena.json', () => expect(checkTableVectors(PrebijenaRules()), isEmpty));
}
