import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_rybky/tg_rybky.dart';

void main() {
  test('vectors/rybky.json', () => expect(checkTableVectors(RybkyRules()), isEmpty));
}
