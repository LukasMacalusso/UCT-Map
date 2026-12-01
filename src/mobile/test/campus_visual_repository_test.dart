import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/data/services/campus_visual_repository.dart';

import 'campus_building_footprints_test.dart' show FootprintBundle;

const registry = 'assets/campus_visuals/registry.json';
const asset = 'assets/campus_visuals/sector.geojson';

Map<String, dynamic> reference() => {
  'type': 'Feature',
  'id': 'reference-6',
  'properties': {
    'campusId': 'campus',
    'kind': 'buildingReference',
    'number': 6,
    'name': 'Capilla',
    'source': 'coordenadas aportadas por el usuario',
    'reviewedAt': '2026-11-29',
    'geometryVerified': true,
    'referenceOnly': true,
  },
  'geometry': {
    'type': 'Point',
    'coordinates': [-72.549789, -38.703456],
  },
};

CampusVisualRepository repo(List<Map<String, dynamic>> features) =>
    CampusVisualRepository(
      bundle: FootprintBundle({
        registry: '{"campuses":{"campus":"sector.geojson"}}',
        asset: jsonEncode({'type': 'FeatureCollection', 'features': features}),
      }),
    );

Map<String, String> realAssets() => {
  for (final file in Directory(
    'assets/campus_visuals',
  ).listSync().whereType<File>())
    file.path: file.readAsStringSync(),
};

void main() {
  test('cargar entidades nuevas mantiene los modelos ilustrativos actuales del mapa', () async {
    final repository = CampusVisualRepository(
      bundle: FootprintBundle(realAssets()),
    );
    const campus = '855f802e-311d-418e-b1a3-80cc2c360625';
    final before = jsonDecode(await repository.load(campus)) as Map;
    final after = jsonDecode(
      await repository.load(
        campus,
        preserveIllustrativeBuildings: true,
        occupiedReferenceNumbers: {4, 5, 15},
        occupiedLocations: [
          [-72.5489697631166, -38.70351125683998],
        ],
      ),
    ) as Map;
    List<dynamic> volumes(Map source) => (source['features'] as List)
        .where((f) => f['properties']['kind'] == 'illustrativeBuilding')
        .toList();
    expect(volumes(after), volumes(before));
    expect(
      (after['features'] as List).any(
        (f) =>
            f['properties']['kind'] == 'buildingReference' &&
            {4, 5, 15}.contains(f['properties']['number']),
      ),
      isFalse,
    );
  });

  test('número real de Campus reemplaza referencia editorial distante sin borrar volúmenes', () async {
    final result = jsonDecode(
      await repo([reference()]).load('campus', occupiedReferenceNumbers: {6}),
    );
    expect(result['features'], isEmpty);
  });

  test('un campus sin datos no hereda referencias de otro campus', () async {
    final result = jsonDecode(await repo([reference()]).load('other')) as Map;
    expect(result['features'], isEmpty);
  });

  test(
    'no duplica una referencia si Campus proporciona una entidad cercana',
    () async {
      final repository = repo([reference()]);
      final withEntity = jsonDecode(
        await repository.load(
          'campus',
          occupiedLocations: [
            [-72.54979, -38.70346],
          ],
        ),
      ) as Map;
      expect(withEntity['features'], isEmpty);
      final withoutEntity = jsonDecode(
        await repository.load(
          'campus',
          occupiedLocations: [
            [-72.548, -38.702],
          ],
        ),
      ) as Map;
      expect(withoutEntity['features'], hasLength(1));
    },
  );

  test(
    'rechaza IDs falsos, falta de revisión y referencias duplicadas',
    () async {
      final fake = reference();
      fake['properties']['buildingId'] = 'inventado';
      await expectLater(repo([fake]).load('campus'), throwsFormatException);
      final unreviewed = reference();
      unreviewed['properties']['geometryVerified'] = false;
      await expectLater(
        repo([unreviewed]).load('campus'),
        throwsFormatException,
      );
      await expectLater(
        repo([reference(), reference()]).load('campus'),
        throwsFormatException,
      );
    },
  );

  test('rechaza polígonos abiertos y coordenadas fuera de WGS84', () async {
    final invalid = reference();
    invalid['geometry']['coordinates'] = [200, -38];
    await expectLater(repo([invalid]).load('campus'), throwsFormatException);
    final area = reference();
    area['properties']['kind'] = 'grass';
    area['geometry'] = {
      'type': 'Polygon',
      'coordinates': [
        [
          [-72.5, -38.7],
          [-72.4, -38.7],
          [-72.4, -38.6],
          [-72.5, -38.6],
        ],
      ],
    };
    await expectLater(repo([area]).load('campus'), throwsFormatException);
  });

  test(
    'los assets reales cargan y conservan las coordenadas aportadas',
    () async {
      final repository = CampusVisualRepository(
        bundle: FootprintBundle(realAssets()),
      );
      final data = jsonDecode(
        await repository.load('855f802e-311d-418e-b1a3-80cc2c360625'),
      ) as Map;
      final features = data['features'] as List;
      final refs = features
          .where((f) => f['properties']['kind'] == 'buildingReference')
          .toList();
      for (final f in refs) {
        expect(f['properties'].containsKey('buildingId'), isFalse);
        expect(f['properties']['referenceOnly'], isTrue);
      }
      final chapel = refs.singleWhere((f) => f['properties']['number'] == 6);
      expect(chapel['geometry']['coordinates'], [
        -72.54978899371268,
        -38.70345590018973,
      ]);
      expect(
        features.where((f) => f['geometry']['type'] == 'Polygon'),
        isNotEmpty,
      );
      expect(features.any((f) => f['properties']['kind'] == 'water'), isFalse);
    },
  );

  test(
    'volumen 4 es ilustrativo y se oculta si Campus incorpora la entidad',
    () async {
      final repository = CampusVisualRepository(
        bundle: FootprintBundle(realAssets()),
      );
      const campusId = '855f802e-311d-418e-b1a3-80cc2c360625';
      final data = jsonDecode(await repository.load(campusId)) as Map;
      final parts = (data['features'] as List)
          .where((f) => f['properties']['kind'] == 'illustrativeBuilding')
          .toList();
      expect(parts, isNotEmpty);
      for (final f in parts) {
        expect(f['properties']['geometryVerified'], isFalse);
        expect(f['properties']['heightEstimated'], isTrue);
        expect(f['properties'].containsKey('buildingId'), isFalse);
      }
      final withEntity = jsonDecode(
        await repository.load(
          campusId,
          occupiedLocations: [
            [-72.5489697631166, -38.70351125683998],
          ],
        ),
      ) as Map;
      expect(
        (withEntity['features'] as List).where(
          (f) =>
              f['properties']['kind'] == 'illustrativeBuilding' &&
              f['properties']['number'] == 4,
        ),
        isEmpty,
      );
    },
  );

  test('cafetería y conexión 15 tienen anclajes distintos y siguen siendo visuales', () async {
    final repository = CampusVisualRepository(
      bundle: FootprintBundle(realAssets()),
    );
    const campusId = '855f802e-311d-418e-b1a3-80cc2c360625';
    final data = jsonDecode(await repository.load(campusId)) as Map;
    final features = data['features'] as List;
    for (final number in [5, 15]) {
      final refs = features.where(
        (f) =>
            f['properties']['kind'] == 'buildingReference' &&
            f['properties']['number'] == number,
      );
      expect(refs, hasLength(1));
      final parts = features.where(
        (f) =>
            f['properties']['kind'] == 'illustrativeBuilding' &&
            f['properties']['number'] == number,
      );
      expect(parts, isNotEmpty);
      for (final f in parts) {
        expect(f['properties']['geometryVerified'], isFalse);
        expect(
          f['properties']['anchorCoordinates'],
          refs.single['geometry']['coordinates'],
        );
        expect(f['properties'].containsKey('buildingId'), isFalse);
      }
    }
    final withCafe = jsonDecode(
      await repository.load(
        campusId,
        occupiedLocations: [
          [-72.54826212251005, -38.70356658941413],
        ],
      ),
    ) as Map;
    final remaining = (withCafe['features'] as List)
        .where((f) => f['properties']['kind'] == 'illustrativeBuilding')
        .toList();
    expect(remaining.any((f) => f['properties']['number'] == 5), isFalse);
    expect(remaining.any((f) => f['properties']['number'] == 15), isTrue);
  });

  test('norte combina sectores, conserva canchas OSM y distingue demarcaciones decorativas', () async {
    final data = jsonDecode(
      await CampusVisualRepository(bundle: FootprintBundle(realAssets()))
          .load('855f802e-311d-418e-b1a3-80cc2c360625'),
    ) as Map;
    final features = data['features'] as List;
    expect(
      features.where((f) => f['properties']['kind'] == 'sportsCourt'),
      hasLength(5),
    );
    expect(
      features.any((f) => f['id'] == 'illustrative-building-4-body'),
      isTrue,
    );
    for (final f in features.where(
      (f) => f['properties']['kind'] == 'courtMarking',
    )) {
      expect(f['properties']['geometryVerified'], isFalse);
      expect(f['properties']['illustrative'], isTrue);
      final parent = features.singleWhere(
        (p) => p['id'] == f['properties']['parentFeatureId'],
      );
      expect(parent['properties']['geometryVerified'], isTrue);
      expect(
        parent['properties']['access'],
        parent['properties']['sport'] == 'soccer' ? 'unknown' : 'private',
      );
    }
    expect(
      features.any(
        (f) =>
            f['properties']['kind'] == 'illustrativeBuilding' &&
            f['properties']['number'] == 14,
      ),
      isTrue,
    );
  });

  test(
    'complejo 12 mantiene su modelo aunque exista en Campus y la ruka es 14',
    () async {
      final data = jsonDecode(
        await CampusVisualRepository(bundle: FootprintBundle(realAssets()))
            .load(
              '855f802e-311d-418e-b1a3-80cc2c360625',
              occupiedLocations: [
                [-72.54642730645514, -38.701308741128464],
              ],
            ),
      ) as Map;
      final features = data['features'] as List;
      final models = features.where(
        (f) => f['properties']['kind'] == 'illustrativeBuilding',
      );
      expect(models.any((f) => f['properties']['number'] == 12), isTrue);
      expect(models.any((f) => f['properties']['number'] == 14), isTrue);
      expect(models.any((f) => f['properties']['number'] == 17), isFalse);
      expect(
        features.singleWhere(
          (f) => f['id'] == 'user-reference-building-14',
        )['properties']['name'],
        contains('Ruka'),
      );
      expect(
        features.singleWhere(
          (f) => f['id'] == 'user-reference-building-17',
        )['properties']['name'],
        isNot(contains('Ruka')),
      );
      expect(
        features.any(
          (f) =>
              f['properties']['kind'] == 'buildingReference' &&
              f['properties']['number'] == 12,
        ),
        isFalse,
      );
      final replacements = models.where(
        (f) => f['properties']['replaceBasemap'] == true,
      );
      expect(replacements.map((f) => f['properties']['number']).toSet(), {
        11,
        12,
        13,
      });
      for (final f in replacements) {
        expect(f['properties']['geometryVerified'], isFalse);
        expect(f['properties']['footprintSource'], isNotEmpty);
        expect(f['properties'].containsKey('buildingId'), isFalse);
      }
    },
  );

  test('rechaza IDs repetidos entre archivos de un campus', () async {
    final encoded = jsonEncode({
      'type': 'FeatureCollection',
      'features': [reference()],
    });
    final r = CampusVisualRepository(
      bundle: FootprintBundle({
        registry: '{"campuses":{"campus":["a.geojson","b.geojson"]}}',
        'assets/campus_visuals/a.geojson': encoded,
        'assets/campus_visuals/b.geojson': encoded,
      }),
    );
    await expectLater(r.load('campus'), throwsFormatException);
  });

  test('rechaza demarcaciones sin cancha o fuera de sus límites', () async {
    final court = reference();
    court['id'] = 'court';
    court['properties'].addAll({'kind': 'sportsCourt', 'sport': 'basketball'});
    court['geometry'] = {
      'type': 'Polygon',
      'coordinates': [
        [
          [-72.55, -38.71],
          [-72.54, -38.71],
          [-72.54, -38.70],
          [-72.55, -38.70],
          [-72.55, -38.71],
        ],
      ],
    };
    final line = reference();
    line['id'] = 'line';
    line['properties'].addAll({
      'kind': 'courtMarking',
      'parentFeatureId': 'court',
      'geometryVerified': false,
      'illustrative': true,
    });
    line['geometry'] = {
      'type': 'LineString',
      'coordinates': [
        [-72.545, -38.705],
        [-72.543, -38.705],
      ],
    };
    await expectLater(repo([line]).load('campus'), throwsFormatException);
    expect(
      jsonDecode(await repo([court, line]).load('campus'))['features'],
      hasLength(2),
    );
    line['geometry']['coordinates'] = [
      [-72.545, -38.705],
      [-72.53, -38.705],
    ];
    await expectLater(
      repo([court, line]).load('campus'),
      throwsFormatException,
    );
  });

  test(
    'no admite pasar un volumen estimado por geometría verificada',
    () async {
      final f = reference();
      f['properties'].addAll({
        'kind': 'illustrativeBuilding',
        'illustrative': true,
        'heightEstimated': true,
        'heightMeters': 10,
        'baseMeters': 0,
        'anchorCoordinates': [-72.549789, -38.703456],
      });
      await expectLater(repo([f]).load('campus'), throwsFormatException);
      f['properties']['geometryVerified'] = false;
      f['properties']['heightMeters'] = -1;
      await expectLater(repo([f]).load('campus'), throwsFormatException);
    },
  );

  test('no permite rutas de archivo ni tipos de capas desconocidos', () async {
    final unsafe = CampusVisualRepository(
      bundle: FootprintBundle({
        registry: '{"campuses":{"campus":"../../other.geojson"}}',
      }),
    );
    await expectLater(unsafe.load('campus'), throwsFormatException);
    final unknown = reference();
    unknown['properties']['kind'] = 'water';
    await expectLater(repo([unknown]).load('campus'), throwsFormatException);
  });
}
