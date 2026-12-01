import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/campus_graph.dart';
import 'package:uct_map/application/navigation/campus_navigation.dart';
import 'package:uct_map/data/services/campus_graph_repository.dart';

import 'campus_graph_repository_test.dart' show MemoryBundle;

void main() {
  const base = 'assets/navigation/drafts/san_juan_pablo_ii';
  final encoded = File('$base.json').readAsStringSync();
  final data = CampusNavigationData.decode(encoded);
  final provenance = jsonDecode(
    File('${base}_provenance.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final source = jsonDecode(
    File('${base}_osm.geojson').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('cada arista conserva un tramo OSM, sin conexiones inferidas', () {
    final ways = {
      for (final raw in source['features'] as List)
        if (raw['geometry']['type'] == 'LineString')
          raw['properties']['osmWayId']: raw['geometry']['coordinates'] as List,
    };
    final refs = provenance['edges'] as List;
    expect(refs.length, data.graph.edges.length);
    for (var i = 0; i < data.graph.edges.length; i++) {
      final edge = data.graph.edges[i];
      final ref = refs[i];
      expect(ref['edgeIndex'], i);
      final ids = ref['osmNodeIds'] as List;
      expect(edge.from, 'osm-node-${ids.first}');
      expect(edge.to, 'osm-node-${ids.last}');
      final from = data.graph.nodes[edge.from]!;
      final to = data.graph.nodes[edge.to]!;
      final geometry = [
        [from.longitude, from.latitude],
        ...edge.geometry,
        [to.longitude, to.latitude],
      ];
      expect(geometry.length, ids.length);
      final original = ways[ref['osmWayId']]!;
      final start = original.indexWhere(
        (point) => jsonEncode(point) == jsonEncode(geometry.first),
      );
      expect(start, greaterThanOrEqualTo(0));
      final forward = original.skip(start).take(geometry.length).toList();
      final reverse = original.reversed.toList();
      final reverseStart = reverse.indexWhere(
        (point) => jsonEncode(point) == jsonEncode(geometry.first),
      );
      expect(
        geometry,
        anyOf(
          equals(forward),
          equals(reverse.skip(reverseStart).take(geometry.length).toList()),
        ),
      );
      expect(
        edge.costMeters,
        closeTo(edgeGeometryLengthMeters(data.graph, edge), 0.001),
      );
    }
  });

  test('no crea rutas entre componentes OSM desconectados', () {
    final components = provenance['components'] as List;
    for (var i = 0; i < components.length; i++) {
      for (var j = i + 1; j < components.length; j++) {
        expect(
          data.graph.shortestPath(components[i].first, components[j].first),
          isNull,
        );
      }
    }
  });

  test('3–7–8–10 no reciben puertas ni rutas de edificios inventadas', () {
    const buildings = [
      '380dd6fc-d784-4c76-a197-c1bf7abc89d9',
      '39aea6f6-6cbf-4e6e-b437-7c4e4f6f0067',
      '1519ce41-b8c9-4772-bd6a-7b4d6bcd5019',
      '70744be3-c795-4a40-813f-07b5121efb39',
    ];
    expect(data.accesses, isEmpty);
    for (var i = 0; i < buildings.length; i++) {
      for (var j = i + 1; j < buildings.length; j++) {
        expect(data.routeBuildings(buildings[i], buildings[j]), isNull);
      }
    }
  });

  test('el borrador OSM es distinto del grafo distribuido', () async {
    final registry = jsonDecode(
      File('assets/navigation/campuses/registry.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final registered = (registry['campuses'] as Map)[data.campusId] as String;
    final distributed = CampusNavigationData.decode(
      File('assets/navigation/campuses/$registered').readAsStringSync(),
    );
    expect(distributed.accesses, isNotEmpty);
    expect(data.accesses, isEmpty);
    final repository = CampusGraphRepository.assetsOnly(
      bundle: MemoryBundle({
        'assets/navigation/campuses/registry.json': jsonEncode({
          'campuses': {data.campusId: 'review.json'},
        }),
        'assets/navigation/campuses/review.json': encoded,
      }),
    );
    expect((await repository.load(data.campusId))!.graph.edges, isNotEmpty);
  });
}
