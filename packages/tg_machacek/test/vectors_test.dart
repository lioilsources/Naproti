import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/vector_test_support.dart';
import 'package:tg_machacek/tg_machacek.dart';

void main() {
  test('vectors/machacek.json', () => expect(checkTableVectors(MachacekRules()), isEmpty));
}
