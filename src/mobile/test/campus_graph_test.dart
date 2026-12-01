import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/campus_graph.dart';

GraphNode node(String id, double longitude, {int? floor}) => GraphNode(
  id: id,
  campusId: 'campus',
  latitude: -38.7,
  longitude: longitude,
  type: 'walkway',
  floor: floor,
);

void main() {
  test('distancia Haversine y origen igual a destino', () {
    expect(haversineMeters(0, 0, 0, 1), closeTo(111195, 10));
    final graph = CampusGraph([node('a', -72.5)], []);
    expect(graph.shortestPath('a', 'a')!.distanceMeters, 0);
    expect(graph.shortestPath('a', 'missing'), isNull);
  });

  test('distancia a segmento detecta ubicación sobre y fuera de ruta', () {
    final route = [
      [-72.5, -38.7],
      [-72.501, -38.7],
    ];
    expect(distanceToPolylineMeters(-38.7, -72.5005, route), lessThan(0.1));
    expect(
      distanceToPolylineMeters(-38.701, -72.5005, route),
      greaterThan(100),
    );
    expect(distanceToPolylineMeters(-38.7, -72.5, []), double.infinity);
  });

  test('elige camino menor y respeta dirección y accesibilidad', () {
    final graph = CampusGraph(
      [node('a', -72.5), node('b', -72.501), node('c', -72.502, floor: 2)],
      [
        const GraphEdge(
          from: 'a',
          to: 'b',
          costMeters: 3,
          bidirectional: false,
          accessible: true,
        ),
        const GraphEdge(from: 'b', to: 'c', costMeters: 4, accessible: false),
        const GraphEdge(from: 'a', to: 'c', costMeters: 12, accessible: true),
      ],
    );
    expect(graph.shortestPath('a', 'c')!.nodes.map((n) => n.id), [
      'a',
      'b',
      'c',
    ]);
    expect(
      graph.shortestPath('a', 'c', accessibleOnly: true)!.distanceMeters,
      12,
    );
    expect(graph.shortestPath('b', 'a')!.distanceMeters, 16);
  });

  test('nodos desconectados y coordenadas fuera del rango', () {
    final graph = CampusGraph(
      [node('a', -72.5), node('b', -72.501), node('c', -72.502)],
      [const GraphEdge(from: 'a', to: 'b', costMeters: 10)],
    );
    expect(graph.shortestPath('a', 'c'), isNull);
    expect(
      graph.nearestNode(-38.7, -72.5, 'campus', maxDistanceMeters: 20)!.id,
      'a',
    );
    expect(
      graph.nearestNode(-38, -72, 'campus', maxDistanceMeters: 20),
      isNull,
    );
    expect(
      graph.nearestNode(-38.7, -72.5, 'otro', maxDistanceMeters: 20),
      isNull,
    );
  });

  test('rechaza nodos duplicados y conexiones inválidas', () {
    expect(
      () => CampusGraph([node('a', -72.5), node('a', -72.5)], []),
      throwsArgumentError,
    );
    expect(
      () => CampusGraph(
        [node('a', -72.5)],
        [const GraphEdge(from: 'a', to: 'missing', costMeters: 1)],
      ),
      throwsArgumentError,
    );
    expect(
      () => CampusGraph(
        [node('a', -72.5), node('b', -72.6)],
        [const GraphEdge(from: 'a', to: 'b', costMeters: -1)],
      ),
      throwsArgumentError,
    );
  });

  test('carga JSON sin asumir accesibilidad y respeta sentido único', () {
    final graph = CampusGraph.fromJson({
      'nodes': [
        {
          'id': 'entry',
          'campusId': 'c',
          'latitude': -38.7,
          'longitude': -72.5,
          'type': 'BuildingEntrance',
        },
        {
          'id': 'room',
          'campusId': 'c',
          'latitude': -38.7,
          'longitude': -72.5,
          'type': 'Room',
          'floor': 2,
          'roomId': 'r',
        },
      ],
      'edges': [
        {
          'from': 'entry',
          'to': 'room',
          'costMeters': 20,
          'bidirectional': false,
        },
      ],
    });
    expect(graph.shortestPath('entry', 'room')!.nodes.last.roomId, 'r');
    expect(graph.shortestPath('room', 'entry'), isNull);
    expect(graph.shortestPath('entry', 'room', accessibleOnly: true), isNull);
  });
}
