import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_ovecky/tg_ovecky.dart';

void main() {
  test('vectors/ovecky.json', () => expect(checkTableVectors(OveckyRules()), isEmpty));
}
