import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_blechy/tg_blechy.dart';

void main() {
  test('vectors/blechy.json', () => expect(checkTableVectors(BlechyRules()), isEmpty));
}
