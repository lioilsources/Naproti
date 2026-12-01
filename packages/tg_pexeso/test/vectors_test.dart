import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_pexeso/tg_pexeso.dart';

void main() {
  test('vectors/pexeso.json', () => expect(checkTableVectors(PexesoRules()), isEmpty));
}
