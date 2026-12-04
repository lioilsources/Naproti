import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_soupana/tg_soupana.dart';

void main() {
  test('vectors/soupana.json', () => expect(checkTableVectors(SoupanaRules()), isEmpty));
}
