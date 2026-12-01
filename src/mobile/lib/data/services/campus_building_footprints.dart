import 'dart:convert';

import 'package:flutter/services.dart';

/// Geometrías visuales revisadas por campus; no modifica la red de navegación.
class CampusBuildingFootprints {
  const CampusBuildingFootprints({this.bundle});
  final AssetBundle? bundle;

  Future<String> load(String campusId, Set<String> buildingIds) async {
    final assets = bundle ?? rootBundle;
    final registry = jsonDecode(
      await assets.loadString('assets/campus_buildings/registry.json'),
    ) as Map<String, dynamic>;
    final file = (registry['campuses'] as Map<String, dynamic>)[campusId];
    if (file == null) return _empty;
    if (file is! String ||
        !RegExp(r'^[a-zA-Z0-9_-]+\.geojson$').hasMatch(file)) {
      throw const FormatException('Archivo de edificios inválido');
    }
    final data = jsonDecode(
      await assets.loadString('assets/campus_buildings/$file'),
    ) as Map<String, dynamic>;
    if (data['type'] != 'FeatureCollection' || data['features'] is! List) {
      throw const FormatException('GeoJSON de edificios inválido');
    }
    final ids = <String>{};
    final selected = <Map<String, dynamic>>[];
    for (final raw in data['features'] as List<dynamic>) {
      final feature = raw as Map<String, dynamic>;
      final properties = feature['properties'] as Map<String, dynamic>;
      final geometry = feature['geometry'] as Map<String, dynamic>;
      final id = properties['buildingId'];
      if (feature['type'] != 'Feature' ||
          id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          properties['campusId'] != campusId ||
          properties['geometryVerified'] != true ||
          properties['absentFromMapboxVerified'] != true ||
          properties['source'] is! String ||
          (properties['source'] as String).trim().isEmpty ||
          properties['reviewedAt'] is! String ||
          DateTime.tryParse(properties['reviewedAt'] as String) == null ||
          geometry['type'] != 'Polygon') {
        throw const FormatException('Edificio sin verificación o duplicado');
      }
      final rings = geometry['coordinates'];
      if (rings is! List || rings.isEmpty)
        throw const FormatException('Polígono vacío');
      for (final rawRing in rings) {
        if (rawRing is! List || rawRing.length < 4)
          throw const FormatException('Anillo inválido');
        for (final p in rawRing) {
          if (p is! List ||
              p.length != 2 ||
              p[0] is! num ||
              p[1] is! num ||
              !(p[0] as num).isFinite ||
              !(p[1] as num).isFinite ||
              (p[0] as num).abs() > 180 ||
              (p[1] as num).abs() > 90) {
            throw const FormatException('Coordenadas inválidas');
          }
        }
        if (rawRing.first[0] != rawRing.last[0] ||
            rawRing.first[1] != rawRing.last[1]) {
          throw const FormatException('Polígono sin cerrar');
        }
      }
      if (buildingIds.contains(id)) selected.add(feature);
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': selected});
  }

  static const _empty = '{"type":"FeatureCollection","features":[]}';
}
