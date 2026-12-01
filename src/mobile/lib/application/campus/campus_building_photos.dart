import '../../domain/entities/building.dart';

/// Fotografías oficiales identificadas para el campus San Juan Pablo II.
/// Se usan solo como respaldo cuando Campus Service no entrega `photoUrl`.
class CampusBuildingPhotos {
  const CampusBuildingPhotos._();

  static const campusSanJuanPabloII = '855f802e-311d-418e-b1a3-80cc2c360625';
  static const _assets = <String, String>{
    '05': 'assets/images/sjp2_classroom.jpg',
    '08': 'assets/images/sjp2_laboratory.jpg',
    '11': 'assets/images/sjp2_building_8_ct_plus.jpg',
    '12': 'assets/images/sjp2_building_14_ruka.jpg',
    '18': 'assets/images/sjp2_building_6.jpg',
    '20': 'assets/images/sjp2_building_5.jpg',
  };

  static String? classroomAssetForCampus(String? campusId) =>
      campusId?.trim() == campusSanJuanPabloII ? _photo('05') : null;

  static String? forBuilding(
    Building building, {
    int? displayNumber,
    String? campusId,
  }) {
    final storedUrl = building.photoUrl?.trim();
    if (storedUrl != null && storedUrl.isNotEmpty) return storedUrl;
    return officialAssetForBuilding(
      building,
      displayNumber: displayNumber,
      campusId: campusId,
    );
  }

  static String? officialAssetForBuilding(
    Building building, {
    int? displayNumber,
    String? campusId,
  }) {
    if ((campusId ?? building.campusId).trim() != campusSanJuanPabloII) {
      return null;
    }

    final name = building.name.trim().toLowerCase();
    final namedNumber = RegExp(r'^edificio\s+(\d+)').firstMatch(name);
    final number =
        displayNumber ??
        (namedNumber == null ? null : int.tryParse(namedNumber.group(1)!));

    // Nombres e identificaciones confirmados por el usuario.
    if (name.contains('ruka') || number == 14) return _photo('12');
    if (name.contains('ct+') || name.contains('ct plus') || number == 8) {
      return _photo('11');
    }
    if (number == 5) return _photo('20');
    if (number == 6) return _photo('18');

    // Las fotos oficiales están identificadas como salas y laboratorios;
    // pueden reutilizarse para edificios con esos nombres.
    if (name.contains('laboratorio') || name.contains('laboratory')) {
      return _photo('08');
    }
    if (name.contains('sala de clase') ||
        name.contains('sala clases') ||
        name.contains('aula')) {
      return _photo('05');
    }
    return null;
  }

  static String _photo(String number) => _assets[number]!;
}
