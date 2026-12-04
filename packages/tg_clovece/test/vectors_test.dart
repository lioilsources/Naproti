import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_clovece/tg_clovece.dart';

void main() {
  test('vectors/clovece.json', () => expect(checkTableVectors(CloveceRules()), isEmpty));
}
