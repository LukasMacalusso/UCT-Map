import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/campus/search_normalization.dart';

void main() {
  test('normaliza mayúsculas, acentos y espacios', () {
    expect(normalizeCampusSearch('  DISEÑO   ÁRBOL  '), 'diseno arbol');
    expect(normalizeCampusSearch('  '), isEmpty);
    expect(normalizeCampusSearch('  Sala   101 '), 'sala 101');
  });
}
