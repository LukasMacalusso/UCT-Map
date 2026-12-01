import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/presentation/screens/map/campuses/campus_camera_policy.dart';

const jpId = '855f802e-311d-418e-b1a3-80cc2c360625';
Campus campus({
  String id = jpId,
  String name = 'Campus San Juan Pablo II',
  double? zoom,
}) => Campus(
  id: id,
  name: name,
  address: '',
  latitude: -38.70258705210351,
  longitude: -72.54796766306328,
  zoom: zoom,
  pitch: 0,
  bearing: 0,
);
void main() {
  test(
    'zoom cero/nulo/fuera de rango usa encuadre cercano sin cambiar el DTO',
    () {
      for (final value in [null, 0.0, 16.0, 21.0, double.nan]) {
        final c = campus(zoom: value),
            p = CampusCameraPolicy.forCampus(campus(zoom: value));
        expect(p.initialZoom(c), 17.3);
        expect(p.minZoom, 17);
        expect(p.maxZoom, 20);
        if (value != null && value.isNaN) {
          expect(c.zoom!.isNaN, isTrue);
        } else {
          expect(c.zoom, value);
        }
      }
      expect(
        CampusCameraPolicy.forCampus(campus()).initialZoom(campus(zoom: 18.2)),
        18.2,
      );
    },
  );
  test('perímetro real centra todo Juan Pablo II con margen y sin cambiar coordenadas', () {
    final raw = jsonDecode(
      File('assets/navigation/campuses/juan_pablo_ii_survey.json')
          .readAsStringSync(),
    ) as Map;
    final ring = (raw['boundary'] as List)
        .map((p) => (p as List).map((v) => (v as num).toDouble()).toList())
        .toList();
    final c = campus(zoom: 0),
        policy = CampusCameraPolicy.forCampus(c, boundary: ring);
    expect(policy.longitude, closeTo(-72.54728405, 1e-8));
    expect(policy.latitude, closeTo(-38.7020557, 1e-8));
    for (final point in ring)
      expect(policy.contains(point[1], point[0]), isTrue);
    expect(policy.west, lessThan(-72.550897));
    expect(policy.north, greaterThan(-38.6995492));
    expect(c.longitude, -72.54796766306328);
    expect(policy.contains(-38.75, -72.6), isFalse);
    expect(
      policy.containsRoute([
        [policy.west, policy.south],
        [policy.east, policy.north],
      ]),
      isTrue,
    );
    expect(
      policy.containsRoute([
        [-72.6, -38.75],
        [policy.longitude, policy.latitude],
      ]),
      isFalse,
    );
    expect(policy.containsRoute([]), isFalse);
  });
  test(
    'encuadre completo de calor/ruta permite zoom menor sin regresar al globo',
    () {
      final policy = CampusCameraPolicy.forCampus(campus());
      expect(policy.fitMinimum(15.4), closeTo(15.15, 1e-8));
      expect(policy.fitMinimum(15.4), lessThan(policy.minZoom));
      expect(policy.fitMinimum(25), 20);
    },
  );
  test('otros campus mantienen su configuración provisional', () {
    final c = campus(id: 'sf', name: 'Campus San Francisco', zoom: 0);
    final p = CampusCameraPolicy.forCampus(c);
    expect(p.minZoom, 17.5);
    expect(p.initialZoom(c), 17.8);
    expect(p.latitude, c.latitude);
    expect(p.longitude, c.longitude);
  });
}
