import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/data/services/campus_graph_repository.dart';

class MemoryBundle extends CachingAssetBundle {
  MemoryBundle(this.files);
  final Map<String, String> files;
  @override
  Future<ByteData> load(String key) async {
    final value = files[key];
    if (value == null) throw StateError('Asset inexistente');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));
  }
}

void main() {
  const registry = 'assets/navigation/campuses/registry.json';
  test('carga únicamente un campus registrado y valida su identidad', () async {
    final bundle = MemoryBundle({
      registry: '{"campuses":{"c":"c.json"}}',
      'assets/navigation/campuses/c.json':
          '{"campusId":"c","version":1,"nodes":[],"edges":[],"accesses":[]}',
    });
    final repository = CampusGraphRepository.assetsOnly(bundle: bundle);
    expect((await repository.load('c'))!.campusId, 'c');
    expect(await repository.load('other'), isNull);
  });
  test('rechaza archivos fuera del directorio y campus diferente', () async {
    final unsafe = CampusGraphRepository.assetsOnly(
      bundle: MemoryBundle({
        registry: '{"campuses":{"c":"../../secret.json"}}',
      }),
    );
    expect(() => unsafe.load('c'), throwsFormatException);
    final mismatch = CampusGraphRepository.assetsOnly(
      bundle: MemoryBundle({
        registry: '{"campuses":{"c":"c.json"}}',
        'assets/navigation/campuses/c.json': '{"campusId":"other","version":1,"nodes":[],"edges":[],"accesses":[]}',
      }),
    );
    expect(() => mismatch.load('c'), throwsFormatException);
  });

  test(
    'rechaza costos menores que la longitud geográfica de una arista',
    () async {
      final bundle = MemoryBundle({
        registry: '{"campuses":{"c":"c.json"}}',
        'assets/navigation/campuses/c.json': jsonEncode({
          'campusId': 'c',
          'version': 1,
          'accesses': [],
          'nodes': [
            {
              'id': 'a',
              'campusId': 'c',
              'latitude': -38.7,
              'longitude': -72.5,
              'type': 'walkway',
            },
            {
              'id': 'b',
              'campusId': 'c',
              'latitude': -38.7,
              'longitude': -72.49,
              'type': 'walkway',
            },
          ],
          'edges': [
            {'from': 'a', 'to': 'b', 'costMeters': 1, 'enabled': true},
          ],
        }),
      });
      await expectLater(
        CampusGraphRepository.assetsOnly(bundle: bundle).load('c'),
        throwsFormatException,
      );
    },
  );
}
