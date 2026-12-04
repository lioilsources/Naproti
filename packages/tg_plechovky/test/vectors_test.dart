import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_plechovky/tg_plechovky.dart';

void main() {
  test('vectors/plechovky.json', () => expect(checkTableVectors(PlechovkyRules()), isEmpty));
}
