import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_zebriky/tg_zebriky.dart';

void main() {
  test('vectors/zebriky.json', () => expect(checkTableVectors(ZebrikyRules()), isEmpty));
}
