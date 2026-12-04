import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_sachy/tg_sachy.dart';

void main() {
  test('vectors/sachy.json', () => expect(checkTableVectors(SachyRules()), isEmpty));
}
