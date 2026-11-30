import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/data/services/campus_building_footprints.dart';

class FootprintBundle extends CachingAssetBundle {
  FootprintBundle(this.files);
  final Map<String, String> files;
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    Uint8List.fromList(
      utf8.encode(files[key] ?? (throw StateError('sin archivo'))),
    ),
  );
}

Map<String, Object> sample(String id) => {
  'type': 'Feature',
  'properties': {
    'buildingId': id,
    'campusId': 'c',
    'geometryVerified': true,
    'absentFromMapboxVerified': true,
    'source': 'levantamiento autorizado',
    'reviewedAt': '2026-11-28',
  },
  'geometry': {
    'type': 'Polygon',
    'coordinates': [
      [
        [-72.5, -38.7],
        [-72.4999, -38.7],
        [-72.4999, -38.6999],
        [-72.5, -38.7],
      ],
    ],
  },
};

void main() {
  const registry = 'assets/campus_buildings/registry.json';
  const asset = 'assets/campus_buildings/c.geojson';
  test(
    'muestra solo edificios verificados presentes en Campus Service',
    () async {
      final repo = CampusBuildingFootprints(
        bundle: FootprintBundle({
          registry: '{"campuses":{"c":"c.geojson"}}',
          asset: jsonEncode({
            'type': 'FeatureCollection',
            'features': [sample('known'), sample('unknown')],
          }),
        }),
      );
      final data = jsonDecode(await repo.load('c', {'known'})) as Map;
      expect((data['features'] as List).length, 1);
      expect(data['features'][0]['properties']['buildingId'], 'known');
      expect(
        (jsonDecode(await repo.load('other', {'known'})) as Map)['features'],
        isEmpty,
      );
    },
  );
  test('rechaza duplicados o edificios sin verificación de Mapbox', () async {
    Future<String> load(List<Map<String, Object>> features) =>
        CampusBuildingFootprints(
          bundle: FootprintBundle({
            registry: '{"campuses":{"c":"c.geojson"}}',
            asset: jsonEncode({
              'type': 'FeatureCollection',
              'features': features,
            }),
          }),
        ).load('c', {'id'});
    await expectLater(
      load([sample('id'), sample('id')]),
      throwsFormatException,
    );
    final missing = sample('id');
    (missing['properties']
            as Map<String, dynamic>)['absentFromMapboxVerified'] =
        false;
    await expectLater(load([missing]), throwsFormatException);
  });
}
