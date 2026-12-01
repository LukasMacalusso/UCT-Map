import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/presentation/screens/map/campuses/campus_area_registry.dart';

Campus campus(String id, String name) =>
    Campus(id: id, name: name, address: '', latitude: -38.7, longitude: -72.5);

void main() {
  test('prefiere Juan Pablo II y respeta selección existente', () {
    final first = campus('sf', 'Campus San Francisco');
    final jp = campus('jp', 'Campus San Juan Pablo II');
    expect(selectInitialCampus([first, jp]), jp);
    expect(selectInitialCampus([first, jp], selectedId: 'sf'), first);
    expect(selectInitialCampus([first]), first);
    expect(selectInitialCampus([]), isNull);
  });
}
