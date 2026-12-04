import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_pinkani/tg_pinkani.dart';

void main() {
  test('vectors/pinkani.json', () => expect(checkTableVectors(PinkaniRules()), isEmpty));
}
