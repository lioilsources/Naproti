import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_knofliky/tg_knofliky.dart';

void main() {
  test('vectors/knofliky.json', () => expect(checkTableVectors(KnoflikyRules()), isEmpty));
}
