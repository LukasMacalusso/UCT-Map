import '../../../../domain/entities/campus.dart';

/// Apariencia del mapa base; no contiene geometrías ni datos de navegación.
bool usesJuanPabloAppearance(Campus? campus) =>
    campus != null &&
    (campus.id == '855f802e-311d-418e-b1a3-80cc2c360625' ||
        campus.name.toLowerCase().contains('juan pablo'));

Map<String, Object> mapAppearanceFor(Campus? campus) {
  final illustrated = usesJuanPabloAppearance(campus);
  return {
    'lightPreset': 'day',
    'theme': 'default',
    'show3dBuildings': true,
    // Standard habilita árboles por defecto; restablecer al salir del campus.
    'show3dTrees': true,
    'showPointOfInterestLabels': false,
    'colorBuildings': illustrated ? '#FFFFFF' : '#C6D2DE',
    'colorLand': illustrated ? '#F0EEDC' : '#F4F6F8',
    'colorEducation': illustrated ? '#E8EBD7' : '#E5EDF7',
    'colorGreenspace': illustrated ? '#83B86B' : '#DCEAD8',
    'colorWater': illustrated ? '#8BC9D9' : '#B6DDE9',
    'colorRoads': '#FFFFFF',
  };
}

/// Una propiedad no soportada no debe impedir aplicar las otras ni los marcadores.
/// El guard evita terminar una apariencia después de cambiar campus o estilo.
Future<void> applyMapAppearance({
  required Map<String, Object> properties,
  required Future<void> Function(String, Object) setProperty,
  required bool Function() isCurrent,
  required void Function(String, Object) onUnsupported,
}) async {
  for (final property in properties.entries) {
    if (!isCurrent()) return;
    try {
      await setProperty(property.key, property.value);
    } catch (error) {
      onUnsupported(property.key, error);
    }
  }
}
