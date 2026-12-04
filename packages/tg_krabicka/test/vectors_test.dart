import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_krabicka/tg_krabicka.dart';

void main() {
  test('vectors/krabicka.json', () => expect(checkTableVectors(KrabickaRules()), isEmpty));
}
