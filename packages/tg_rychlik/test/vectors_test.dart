import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_rychlik/tg_rychlik.dart';

void main() {
  test('vectors/rychlik.json', () => expect(checkTableVectors(RychlikRules()), isEmpty));
}
