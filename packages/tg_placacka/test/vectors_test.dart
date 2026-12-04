import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_placacka/tg_placacka.dart';

void main() {
  test('vectors/placacka.json', () => expect(checkTableVectors(PlacackaRules()), isEmpty));
}
