import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_sneci/tg_sneci.dart';

void main() {
  test('vectors/sneci.json', () => expect(checkTableVectors(SneciRules()), isEmpty));
}
