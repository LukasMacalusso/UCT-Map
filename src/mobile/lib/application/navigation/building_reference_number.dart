import '../../domain/entities/building.dart';

/// Número editorial explícito: nunca se usa para asociar accesos ni IDs.
int? campusBuildingNumber(Building building) {
  final name = building.name.trim().toLowerCase();
  final explicit = RegExp(r'^edificio\s+(\d+)(?:\s|$)').firstMatch(name);
  if (explicit != null) return int.tryParse(explicit.group(1)!);
  if (building.campusId == '855f802e-311d-418e-b1a3-80cc2c360625') {
    return const {
      'faad': 1,
      'diseño': 2,
      'agustina hidalgo': 3,
      'ricardo ferrando': 7,
      'adalberto salas': 8,
      'waldomerchant': 10,
      'waldo merchant': 10,
      'complejo deportivo': 12,
    }[name];
  }
  return null;
}
