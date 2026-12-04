import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_pretahovana/tg_pretahovana.dart';

void main() {
  test('vectors/pretahovana.json', () => expect(checkTableVectors(PretahovanaRules()), isEmpty));
}
