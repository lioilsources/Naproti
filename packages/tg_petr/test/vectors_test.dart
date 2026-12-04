import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_petr/tg_petr.dart';

void main() {
  test('vectors/petr.json', () => expect(checkTableVectors(PetrRules()), isEmpty));
}
