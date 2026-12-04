import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_petanque/tg_petanque.dart';

void main() {
  test('vectors/petanque.json', () => expect(checkTableVectors(PetanqueRules()), isEmpty));
}
