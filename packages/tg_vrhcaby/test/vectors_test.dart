import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_vrhcaby/tg_vrhcaby.dart';

void main() {
  test('vectors/vrhcaby.json', () => expect(checkTableVectors(VrhcabyRules()), isEmpty));
}
