import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Datos decorativos y puntos de referencia; nunca son destinos de navegación.
class CampusVisualRepository {
  const CampusVisualRepository({this.bundle});
  final AssetBundle? bundle;
  static const empty = '{"type":"FeatureCollection","features":[]}';

  Future<String> load(
    String campusId, {
    List<List<double>> occupiedLocations = const [],
    Set<int> occupiedReferenceNumbers = const {},
    bool preserveIllustrativeBuildings = false,
  }) async {
    final assets = bundle ?? rootBundle;
    final registry = jsonDecode(
      await assets.loadString('assets/campus_visuals/registry.json'),
    ) as Map<String, dynamic>;
    final entry = (registry['campuses'] as Map<String, dynamic>)[campusId];
    if (entry == null) return empty;
    final files = entry is String ? [entry] : entry;
    if (files is! List ||
        files.isEmpty ||
        files.toSet().length != files.length) {
      throw const FormatException('Registro visual inválido');
    }
    final rawFeatures = <dynamic>[];
    for (final file in files) {
      if (file is! String ||
          !RegExp(r'^[a-zA-Z0-9_-]+\.geojson$').hasMatch(file)) {
        throw const FormatException('Archivo visual inválido');
      }
      final data = jsonDecode(
        await assets.loadString('assets/campus_visuals/$file'),
      ) as Map<String, dynamic>;
      if (data['type'] != 'FeatureCollection' || data['features'] is! List) {
        throw const FormatException('Colección visual inválida');
      }
      rawFeatures.addAll(data['features'] as List);
    }
    final ids = <String>{};
    final selected = <Map<String, dynamic>>[];
    final courts = <String, List<List<double>>>{};
    for (final raw in rawFeatures) {
      final feature = raw as Map<String, dynamic>;
      final p = feature['properties'] as Map<String, dynamic>;
      final geometry = feature['geometry'] as Map<String, dynamic>;
      final id = feature['id'];
      if (feature['type'] != 'Feature' ||
          id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          p['campusId'] != campusId ||
          (['illustrativeBuilding', 'courtMarking'].contains(p['kind'])
              ? p['geometryVerified'] != false
              : p['geometryVerified'] != true) ||
          p['source'] is! String ||
          (p['source'] as String).trim().isEmpty ||
          p['reviewedAt'] is! String ||
          DateTime.tryParse(p['reviewedAt'] as String) == null) {
        throw const FormatException(
          'Elemento visual sin procedencia o duplicado',
        );
      }
      switch (p['kind']) {
        case 'buildingReference':
          if (geometry['type'] != 'Point' ||
              p['referenceOnly'] != true ||
              p.containsKey('buildingId') ||
              p['number'] is! int ||
              (p['number'] as int) <= 0 ||
              p['name'] is! String ||
              (p['name'] as String).trim().isEmpty) {
            throw const FormatException('Referencia visual inválida');
          }
          final point = _point(geometry['coordinates']);
          // Si Campus incorpora la entidad, prevalece su marcador y su ficha.
          // 15 m es una tolerancia de deduplicación, no una asociación de IDs.
          if (occupiedReferenceNumbers.contains(p['number']) ||
              occupiedLocations.any((other) => _distance(point, other) <= 15)) {
            continue;
          }
        case 'illustrativeBuilding':
          final height = p['heightMeters'], base = p['baseMeters'];
          if (p['illustrative'] != true ||
              p['heightEstimated'] != true ||
              p.containsKey('buildingId') ||
              p['number'] is! int ||
              (p['number'] as int) <= 0 ||
              height is! num ||
              base is! num ||
              !height.isFinite ||
              !base.isFinite ||
              base < 0 ||
              height <= base ||
              height > 30) {
            throw const FormatException('Volumen ilustrativo inválido');
          }
          final replacement = p['replaceBasemap'];
          if ((replacement != null && replacement is! bool) ||
              (replacement == true &&
                  (p['footprintSource'] is! String ||
                      (p['footprintSource'] as String).trim().isEmpty))) {
            throw const FormatException('Reemplazo visual sin procedencia');
          }
          final anchor = _point(p['anchorCoordinates']);
          if (!preserveIllustrativeBuildings &&
              replacement != true &&
              occupiedLocations.any(
                (other) => _distance(anchor, other) <= 15,
              )) {
            continue;
          }
          _polygon(geometry);
        case 'sportsCourt':
          if (!['basketball', 'tennis', 'soccer'].contains(p['sport'])) {
            throw const FormatException('Deporte no admitido');
          }
          _polygon(geometry);
          courts[id] = ((geometry['coordinates'] as List).first as List)
              .map(_point)
              .toList();
        case 'courtMarking':
          final parent = courts[p['parentFeatureId']];
          if (p['illustrative'] != true ||
              p.containsKey('buildingId') ||
              parent == null ||
              geometry['type'] != 'LineString') {
            throw const FormatException('Demarcación sin cancha de referencia');
          }
          final rawPoints = geometry['coordinates'];
          if (rawPoints is! List || rawPoints.length < 2) {
            throw const FormatException('Demarcación inválida');
          }
          final points = rawPoints.map(_point).toList();
          for (var i = 0; i < points.length; i++) {
            if (!_inside(points[i], parent)) {
              throw const FormatException('Demarcación fuera de la cancha');
            }
            if (i > 0) {
              for (var edge = 1; edge < parent.length; edge++) {
                if (_crosses(
                  points[i - 1],
                  points[i],
                  parent[edge - 1],
                  parent[edge],
                )) {
                  throw const FormatException(
                    'Demarcación cruza el límite de la cancha',
                  );
                }
              }
              for (var j = 1; j <= 10; j++) {
                final f = j / 10;
                if (!_inside([
                  points[i - 1][0] + f * (points[i][0] - points[i - 1][0]),
                  points[i - 1][1] + f * (points[i][1] - points[i - 1][1]),
                ], parent)) {
                  throw const FormatException(
                    'Demarcación cruza el límite de la cancha',
                  );
                }
              }
            }
          }
        case 'parking':
        case 'grass':
        case 'garden':
        case 'wood':
        case 'paving':
          _polygon(geometry);
        default:
          throw const FormatException('Tipo visual no admitido');
      }
      selected.add(feature);
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': selected});
  }

  bool _crosses(
    List<double> a,
    List<double> b,
    List<double> c,
    List<double> d,
  ) {
    double side(List<double> p, List<double> q, List<double> r) =>
        (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]);
    return side(a, b, c) * side(a, b, d) < 0 &&
        side(c, d, a) * side(c, d, b) < 0;
  }

  bool _inside(List<double> point, List<List<double>> ring) {
    var inside = false;
    for (var i = 1; i < ring.length; i++) {
      final a = ring[i - 1], b = ring[i];
      if ((a[1] > point[1]) != (b[1] > point[1]) &&
          point[0] < (b[0] - a[0]) * (point[1] - a[1]) / (b[1] - a[1]) + a[0]) {
        inside = !inside;
      }
    }
    return inside;
  }

  void _polygon(Map<String, dynamic> geometry) {
    if (geometry['type'] != 'Polygon') {
      throw const FormatException('Área visual inválida');
    }
    final rings = geometry['coordinates'];
    if (rings is! List || rings.isEmpty) {
      throw const FormatException('Polígono visual vacío');
    }
    for (final rawRing in rings) {
      if (rawRing is! List || rawRing.length < 4) {
        throw const FormatException('Anillo visual inválido');
      }
      final ring = rawRing.map(_point).toList();
      if (ring.first[0] != ring.last[0] || ring.first[1] != ring.last[1]) {
        throw const FormatException('Polígono visual sin cerrar');
      }
    }
  }

  List<double> _point(dynamic value) {
    if (value is! List ||
        value.length != 2 ||
        value[0] is! num ||
        value[1] is! num ||
        !(value[0] as num).isFinite ||
        !(value[1] as num).isFinite ||
        (value[0] as num).abs() > 180 ||
        (value[1] as num).abs() > 90) {
      throw const FormatException('Coordenadas visuales inválidas');
    }
    return [(value[0] as num).toDouble(), (value[1] as num).toDouble()];
  }

  double _distance(List<double> a, List<double> b) {
    final lat1 = a[1] * math.pi / 180, lat2 = b[1] * math.pi / 180;
    final dlat = lat2 - lat1, dlon = (b[0] - a[0]) * math.pi / 180;
    final h =
        math.pow(math.sin(dlat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dlon / 2), 2);
    return 6371000 * 2 * math.asin(math.sqrt(h.clamp(0, 1)));
  }
}
