import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_postreh/tg_postreh.dart';

void main() {
  test('vectors/postreh.json', () => expect(checkTableVectors(PostrehRules()), isEmpty));
}
