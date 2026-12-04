import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_mankala/tg_mankala.dart';

void main() {
  test('vectors/mankala.json', () => expect(checkTableVectors(MankalaRules()), isEmpty));
}
