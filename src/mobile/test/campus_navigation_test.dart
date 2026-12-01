import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/campus_graph.dart';
import 'package:uct_map/application/navigation/campus_navigation.dart';

GraphNode n(String id, double lon, {String? building, String? room}) =>
    GraphNode(
      id: id,
      campusId: 'campus',
      latitude: -38.7,
      longitude: lon,
      type: room != null
          ? 'room'
          : building != null
          ? 'buildingEntrance'
          : 'walkway',
      buildingId: building,
      roomId: room,
    );
BuildingAccess a(
  String id,
  String building,
  String node,
  double lon, {
  bool enabled = true,
  bool enter = true,
  bool exit = true,
  bool accessible = false,
}) => BuildingAccess(
  id: id,
  campusId: 'campus',
  buildingId: building,
  name: id,
  nodeId: node,
  latitude: -38.7,
  longitude: lon,
  enabled: enabled,
  canEnter: enter,
  canExit: exit,
  accessible: accessible,
);

void main() {
  test('GPS lejos del grafo usa el nodo exterior más cercano con salida al destino', () {
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: CampusGraph(
        [
          n('sin-salida', -72.5000),
          n('callejon', -72.5001),
          n('inicio', -72.5010),
          n('otro-inicio', -72.5015),
          n('acceso', -72.5020, building: 'destino'),
          n('sala', -72.5021, building: 'destino', room: 'sala-1'),
        ],
        [
          const GraphEdge(
            from: 'callejon',
            to: 'sin-salida',
            costMeters: 8,
            bidirectional: false,
          ),
          const GraphEdge(from: 'inicio', to: 'acceso', costMeters: 90),
          const GraphEdge(from: 'inicio', to: 'otro-inicio', costMeters: 45),
          const GraphEdge(from: 'otro-inicio', to: 'acceso', costMeters: 45),
          const GraphEdge(
            from: 'acceso',
            to: 'sala',
            costMeters: 10,
            type: 'corridor',
          ),
        ],
      ),
      accesses: [a('acceso', 'destino', 'acceso', -72.5020)],
    );
    const latitude = -38.6998;
    const longitude = -72.5;
    expect(
      data.alternativesFromLocation(
        latitude,
        longitude,
        'destino',
        accuracyMeters: 5,
        segmentAccessConfirmed: true,
      ),
      isNull,
    );
    final routes = data
        .routesFromNearestOutdoorNode(
          latitude,
          longitude,
          'destino',
          roomId: 'sala-1',
          limit: 2,
        )
        .routes;
    expect(routes, hasLength(2));
    for (final route in routes) {
      expect(route.originNode.id, 'inicio');
      expect(route.route.coordinates.first, [-72.5010, -38.7]);
      expect(route.route.nodes.last.id, 'sala');
      expect(route.interiorAvailable, isTrue);
    }
    expect(
      data
          .routesFromNearestOutdoorNode(latitude, longitude, 'desconocido')
          .routes,
      isEmpty,
    );
  });

  test('edificios 3 y 10: usa el atajo y el par de accesos de menor costo', () {
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: CampusGraph(
        [
          n('a', -72.5, building: '3'),
          n('b', -72.501, building: '3'),
          n('c', -72.502, building: '10'),
          n('d', -72.503, building: '10'),
        ],
        [
          const GraphEdge(from: 'a', to: 'c', costMeters: 90),
          const GraphEdge(
            from: 'b',
            to: 'd',
            costMeters: 12,
            geometry: [
              [-72.5015, -38.7001],
            ],
          ),
          const GraphEdge(from: 'b', to: 'c', costMeters: 2, enabled: false),
        ],
      ),
      accesses: [
        a('salida A', '3', 'a', -72.5),
        a('salida B', '3', 'b', -72.501),
        a('entrada C', '10', 'c', -72.502),
        a('entrada D', '10', 'd', -72.503),
      ],
    );
    final route = data.routeBuildings('3', '10')!;
    expect(route.origin.id, 'salida B');
    expect(route.destination.id, 'entrada D');
    expect(route.route.distanceMeters, 12);
    expect(route.route.coordinates[1], [-72.5015, -38.7001]);
    final reloaded = CampusNavigationData.decode(data.encode());
    expect(reloaded.routeBuildings('3', '10')!.route.distanceMeters, 12);
    expect(reloaded.graph.edges[1].geometry.first, [-72.5015, -38.7001]);
  });

  test('accesos deshabilitados, desconexión y sala sin interior', () {
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: CampusGraph(
        [n('a', -72.5, building: '3'), n('b', -72.501, building: '10')],
        [const GraphEdge(from: 'a', to: 'b', costMeters: 10)],
      ),
      accesses: [
        a('salida', '3', 'a', -72.5),
        a('cerrada', '10', 'b', -72.501, enabled: false),
      ],
    );
    expect(data.routeBuildings('3', '10'), isNull);
    final open = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: data.graph,
      accesses: [
        a('salida', '3', 'a', -72.5),
        a('entrada', '10', 'b', -72.501),
      ],
    );
    expect(
      open.routeBuildings('3', '10', roomId: 'sala')!.interiorAvailable,
      isFalse,
    );
    expect(open.routeBuildings('3', '10', accessibleOnly: true), isNull);
  });

  test('una sala con conexiones interiores se alcanza desde su entrada', () {
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: CampusGraph(
        [
          n('a', -72.5, building: '3'),
          n('b', -72.501, building: '10'),
          n('room', -72.501, building: '10', room: 'sala-2'),
        ],
        [
          const GraphEdge(from: 'a', to: 'b', costMeters: 10),
          const GraphEdge(from: 'b', to: 'room', costMeters: 8, type: 'stairs'),
        ],
      ),
      accesses: [
        a('salida', '3', 'a', -72.5),
        a('entrada', '10', 'b', -72.501),
      ],
    );
    final route = data.routeBuildings('3', '10', roomId: 'sala-2')!;
    expect(route.interiorAvailable, isTrue);
    expect(route.route.distanceMeters, 18);
    expect(route.route.nodes.map((node) => node.id), ['a', 'b', 'room']);
  });

  test('atraviesa un edificio solo por accesos interiores habilitados', () {
    GraphNode entrance(String id, String building, double lon) =>
        n(id, lon, building: building);
    final graph = CampusGraph(
      [
        entrance('start', '3', -72.5),
        entrance('in', '7', -72.50001),
        const GraphNode(
          id: 'corridor',
          campusId: 'campus',
          latitude: -38.7,
          longitude: -72.50002,
          type: 'corridor',
          buildingId: '7',
        ),
        entrance('out', '7', -72.50003),
        entrance('finish', '10', -72.50004),
      ],
      [
        const GraphEdge(from: 'start', to: 'in', costMeters: 2),
        const GraphEdge(from: 'in', to: 'corridor', costMeters: 2),
        const GraphEdge(from: 'corridor', to: 'out', costMeters: 2),
        const GraphEdge(from: 'out', to: 'finish', costMeters: 2),
        const GraphEdge(from: 'start', to: 'finish', costMeters: 20),
      ],
    );
    CampusNavigationData network(bool open) => CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: graph,
      accesses: [
        a('origen', '3', 'start', -72.5),
        a('entrada intermedia', '7', 'in', -72.50001),
        a('salida intermedia', '7', 'out', -72.50003, enabled: open),
        a('destino', '10', 'finish', -72.50004),
      ],
    );
    expect(network(true).routeBuildings('3', '10')!.route.distanceMeters, 8);
    expect(network(false).routeBuildings('3', '10')!.route.distanceMeters, 20);
  });

  test('rechaza conexiones directas desde el exterior hacia una sala', () {
    final graph = CampusGraph(
      [n('outside', -72.5), n('room', -72.50001, building: '10', room: 'sala')],
      [const GraphEdge(from: 'outside', to: 'room', costMeters: 3)],
    );
    expect(
      () => CampusNavigationData(
        campusId: 'campus',
        version: 1,
        graph: graph,
        accesses: [],
      ),
      throwsFormatException,
    );
  });

  test('ruta accesible no atraviesa un acceso intermedio inaccesible', () {
    final graph = CampusGraph(
      [
        n('start', -72.5, building: '3'),
        n('middle', -72.50001, building: '7'),
        n('finish', -72.50002, building: '10'),
      ],
      [
        const GraphEdge(
          from: 'start',
          to: 'middle',
          costMeters: 2,
          accessible: true,
        ),
        const GraphEdge(
          from: 'middle',
          to: 'finish',
          costMeters: 2,
          accessible: true,
        ),
        const GraphEdge(
          from: 'start',
          to: 'finish',
          costMeters: 10,
          accessible: true,
        ),
      ],
    );
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: graph,
      accesses: [
        a('origen', '3', 'start', -72.5, accessible: true),
        a('intermedio', '7', 'middle', -72.50001),
        a('destino', '10', 'finish', -72.50002, accessible: true),
      ],
    );
    expect(data.routeBuildings('3', '10')!.route.distanceMeters, 4);
    expect(
      data
          .routeBuildings('3', '10', accessibleOnly: true)!
          .route
          .distanceMeters,
      10,
    );
  });

  test(
    'la proyección respeta sentido y no crea una conexión GPS artificial',
    () {
      final graph = CampusGraph(
        [n('a', -72.5), n('b', -72.501)],
        [
          const GraphEdge(
            from: 'a',
            to: 'b',
            costMeters: 100,
            bidirectional: false,
          ),
        ],
      );
      final p = nearestWalkableSegment(
        graph,
        -38.7,
        -72.5005,
        maxDistanceMeters: 20,
      )!;
      expect(p.fraction, closeTo(0.5, .01));
      expect(
        routeFromProjection(graph, p, 'b', segmentAccessConfirmed: false),
        isNull,
      );
      final route = routeFromProjection(
        graph,
        p,
        'b',
        segmentAccessConfirmed: true,
      )!;
      expect(route.distanceMeters, closeTo(50, 1));
      expect(route.coordinates.first, [p.longitude, p.latitude]);
      expect(
        routeFromProjection(graph, p, 'a', segmentAccessConfirmed: true),
        isNull,
      );
      expect(
        nearestWalkableSegment(graph, -38.8, -72.5, maxDistanceMeters: 20),
        isNull,
      );
    },
  );

  test(
    'ruta sintética entre edificios 3, 7, 8 y 10 conserva atajos verificados',
    () {
      final graph = CampusGraph(
        [
          n('3', -72.50000),
          n('7', -72.49999),
          n('8', -72.49998),
          n('10', -72.49997),
        ],
        [
          const GraphEdge(from: '3', to: '7', costMeters: 4),
          const GraphEdge(from: '7', to: '8', costMeters: 4),
          const GraphEdge(from: '8', to: '10', costMeters: 4),
          const GraphEdge(from: '3', to: '10', costMeters: 20),
          const GraphEdge(from: '3', to: '8', costMeters: 3, enabled: false),
        ],
      );
      final route = graph.shortestPath('3', '10')!;
      expect(route.nodes.map((node) => node.id), ['3', '7', '8', '10']);
      expect(route.distanceMeters, 12);
      expect(route.distanceMeters, lessThan(20));
      expect(route.coordinates.length, 4);
    },
  );

  test('descarta duplicados consecutivos sin suavizar ni crear atajos', () {
    expect(
      removeRepeatedPoints([
        [1, 2],
        [1, 2],
        [2, 2],
        [1, 2],
      ]),
      [
        [1, 2],
        [2, 2],
        [1, 2],
      ],
    );
  });

  test('GPS inicia en segmento cercano solo con precisión y confirmación', () {
    final graph = CampusGraph(
      [n('path', -72.5000), n('entrance', -72.5010, building: '10')],
      [const GraphEdge(from: 'path', to: 'entrance', costMeters: 100)],
    );
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: graph,
      accesses: [a('entrada', '10', 'entrance', -72.5010)],
    );
    expect(
      data.routeFromLocation(
        -38.7,
        -72.5005,
        '10',
        accuracyMeters: 5,
        segmentAccessConfirmed: false,
      ),
      isNull,
    );
    expect(
      data.routeFromLocation(
        -38.7,
        -72.5005,
        '10',
        accuracyMeters: 21,
        segmentAccessConfirmed: true,
      ),
      isNull,
    );
    final route = data.routeFromLocation(
      -38.7,
      -72.5005,
      '10',
      accuracyMeters: 5,
      segmentAccessConfirmed: true,
    )!;
    expect(route.route.distanceMeters, closeTo(50, 1));
    expect(route.route.coordinates.first, [
      route.projection.longitude,
      route.projection.latitude,
    ]);
    expect(route.destination.id, 'entrada');
  });

  test(
    'ordena alternativas sin ciclos por tiempo, con penalización de escaleras',
    () {
      final graph = CampusGraph(
        [
          n('start', -72.5, building: '3'),
          n('stairs', -72.50001),
          n('ramp', -72.50002),
          n('walk', -72.50003),
          n('finish', -72.50004, building: '10'),
        ],
        [
          const GraphEdge(
            from: 'start',
            to: 'stairs',
            costMeters: 2,
            type: 'stairs',
          ),
          const GraphEdge(from: 'stairs', to: 'finish', costMeters: 2),
          const GraphEdge(from: 'start', to: 'ramp', costMeters: 3),
          const GraphEdge(from: 'ramp', to: 'finish', costMeters: 3),
          const GraphEdge(from: 'start', to: 'walk', costMeters: 5),
          const GraphEdge(from: 'walk', to: 'finish', costMeters: 5),
        ],
      );
      final data = CampusNavigationData(
        campusId: 'campus',
        version: 1,
        graph: graph,
        accesses: [
          a('salida', '3', 'start', -72.5),
          a('entrada', '10', 'finish', -72.50004),
        ],
      );
      final alternatives = data.alternativesBetweenBuildings('3', '10');
      expect(alternatives.routes.length, 3);
      expect(
        alternatives.routes.map((r) => r.accessRoute.route.distanceMeters),
        [6, 10, 4],
      );
      expect(alternatives.routes[0].durationSeconds, closeTo(6 / 1.3, .001));
      expect(
        alternatives.routes[2].durationSeconds,
        closeTo(4 / 1.3 + 15, .001),
      );
      for (final route in alternatives.routes) {
        final ids = route.accessRoute.route.nodes.map((n) => n.id).toList();
        expect(ids.toSet().length, ids.length);
      }
    },
  );

  test('alternativas casi idénticas no se duplican', () {
    final graph = CampusGraph(
      [
        n('s', -72.5, building: '3'),
        n('a', -72.50001),
        n('b', -72.50002),
        n('t', -72.50003, building: '10'),
      ],
      [
        const GraphEdge(from: 's', to: 'a', costMeters: 100),
        const GraphEdge(from: 'a', to: 't', costMeters: 1),
        const GraphEdge(from: 'a', to: 'b', costMeters: 1),
        const GraphEdge(from: 'b', to: 't', costMeters: 1),
      ],
    );
    final data = CampusNavigationData(
      campusId: 'campus',
      version: 1,
      graph: graph,
      accesses: [
        a('salida', '3', 's', -72.5),
        a('entrada', '10', 't', -72.50003),
      ],
    );
    expect(data.alternativesBetweenBuildings('3', '10').routes.length, 1);
  });

  test(
    'alternativas desde GPS dividen el tramo sin crear conexión artificial',
    () {
      final graph = CampusGraph(
        [n('a', -72.5), n('b', -72.501, building: '10')],
        [
          const GraphEdge(
            from: 'a',
            to: 'b',
            costMeters: 100,
            bidirectional: false,
          ),
        ],
      );
      final data = CampusNavigationData(
        campusId: 'campus',
        version: 1,
        graph: graph,
        accesses: [a('entrada', '10', 'b', -72.501)],
      );
      expect(
        data.alternativesFromLocation(
          -38.7,
          -72.5005,
          '10',
          accuracyMeters: 5,
          segmentAccessConfirmed: false,
        ),
        isNull,
      );
      final alternatives = data.alternativesFromLocation(
        -38.7,
        -72.5005,
        '10',
        accuracyMeters: 5,
        segmentAccessConfirmed: true,
      )!;
      expect(alternatives.result.routes, hasLength(1));
      final route = alternatives.result.routes.single.accessRoute.route;
      expect(route.distanceMeters, closeTo(50, 1));
      expect(route.coordinates.first, [
        alternatives.projection.longitude,
        alternatives.projection.latitude,
      ]);
      expect(route.coordinates.last, [-72.501, -38.7]);
    },
  );
}
