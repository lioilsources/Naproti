import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_zajic/tg_zajic.dart';

void main() {
  test('vectors/zajic.json', () => expect(checkTableVectors(ZajicRules()), isEmpty));
}
