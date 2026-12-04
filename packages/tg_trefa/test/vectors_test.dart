import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_trefa/tg_trefa.dart';

void main() {
  test('vectors/trefa.json', () => expect(checkTableVectors(TrefaRules()), isEmpty));
}
