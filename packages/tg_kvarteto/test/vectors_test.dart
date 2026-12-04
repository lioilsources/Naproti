import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_kvarteto/tg_kvarteto.dart';

void main() {
  test('vectors/kvarteto.json', () => expect(checkTableVectors(KvartetoRules()), isEmpty));
}
