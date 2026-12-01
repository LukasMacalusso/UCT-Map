import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/building_reference_number.dart';
import 'package:uct_map/data/models/building_model.dart';
import 'package:uct_map/domain/entities/building.dart';

void main() {
  test('conserva categoría, horario y foto reales del DTO de Campus', () {
    final b = BuildingModel.fromJson({
      'id': 'id',
      'campusId': 'c',
      'name': 'Edificio 15',
      'floorsCount': 1,
      'latitude': -38.7,
      'longitude': -72.5,
      'categoryId': 'cat',
      'categoryName': 'Cafetería',
      'categoryIcon': 'coffee',
      'openTime': '08:30:00',
      'closeTime': '20:00:00',
      'photoUrl': null,
    });
    expect(b.categoryId, 'cat');
    expect(b.categoryName, 'Cafetería');
    expect(b.categoryIcon, 'coffee');
    expect(b.displaySchedule, '08:30 – 20:00');
    expect(b.photoUrl, isNull);
    expect(Building.fromJson(b.toJson()).displaySchedule, b.displaySchedule);
    expect(campusBuildingNumber(b), 15);
  });
  test('DTO anterior con campos opcionales ausentes sigue siendo válido', () {
    final b = BuildingModel.fromJson({
      'id': 'id',
      'campusId': 'c',
      'name': 'Edificio de prueba',
    });
    expect(b.displaySchedule, isEmpty);
    expect(b.categoryName, isNull);
    expect(campusBuildingNumber(b), isNull);
  });
}
