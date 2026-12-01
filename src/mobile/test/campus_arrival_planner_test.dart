import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/campus_graph.dart';
import 'package:uct_map/application/navigation/campus_navigation.dart';
import 'package:uct_map/data/services/campus_arrival_planner.dart';
import 'package:uct_map/data/services/walking_directions.dart';

// Red sintética: no contiene coordenadas de caminos de producción.
GraphNode node(
  String id,
  double lon, {
  String type = 'walkway',
  String? building,
  String? room,
  int? floor,
}) => GraphNode(
  id: id,
  campusId: 'c',
  latitude: 0,
  longitude: lon,
  type: type,
  buildingId: building,
  roomId: room,
  floor: floor,
  accessible: true,
);
GraphEdge edge(
  GraphNode a,
  GraphNode b, {
  bool bidirectional = true,
  bool enabled = true,
  String type = 'walkway',
}) => GraphEdge(
  from: a.id,
  to: b.id,
  costMeters: haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude),
  bidirectional: bidirectional,
  enabled: enabled,
  accessible: true,
  type: type,
);
BuildingAccess access(GraphNode n, {bool enabled = true, bool enter = true}) =>
    BuildingAccess(
      id: 'access-${n.id}',
      campusId: 'c',
      buildingId: n.buildingId!,
      name: n.id,
      nodeId: n.id,
      latitude: n.latitude,
      longitude: n.longitude,
      enabled: enabled,
      canEnter: enter,
      canExit: true,
      accessible: true,
    );
CampusNavigationData network({
  bool blockA = false,
  bool disableDoor = false,
  bool reverseB = false,
  bool withRoom = false,
}) {
  final a = node('gate-a', .001, type: 'campusEntrance'),
      b = node('gate-b', .002, type: 'campusEntrance');
  final door = node(
    'door',
    .0021,
    type: 'buildingEntrance',
    building: 'building',
    floor: 0,
  );
  final room = node(
    'room',
    .0022,
    type: 'room',
    building: 'building',
    room: 'real-room',
    floor: 0,
  );
  return CampusNavigationData(
    campusId: 'c',
    version: 1,
    graph: CampusGraph(
      [a, b, door, if (withRoom) room],
      [
        edge(a, door, enabled: !blockA),
        reverseB ? edge(door, b, bidirectional: false) : edge(b, door),
        if (withRoom) edge(door, room, type: 'corridor'),
      ],
    ),
    accesses: [access(door, enabled: !disableDoor)],
  );
}

class FakeExterior implements ExteriorWalkingRouter {
  FakeExterior(this.response);
  final Future<WalkingRoute> Function(double latitude, double longitude)
  response;
  final calls = <List<double>>[];
  @override
  Future<WalkingRoute> routeBetweenCoordinates(
    double latitude,
    double longitude,
    double toLat,
    double toLon,
  ) async {
    calls.add([toLon, toLat]);
    return response(toLat, toLon);
  }
}

WalkingRoute exterior(double lon, {double duration = 100, double? endLon}) =>
    WalkingRoute(
      [
        [0.0, -.01],
        [endLon ?? lon, 0.0],
      ],
      1000,
      duration,
    );
void main() {
  test('elige menor tiempo completo: entrada exterior cercana pierde por recorrido interno', () async {
    final data = network();
    final router = FakeExterior(
      (_, lon) async => exterior(lon, duration: lon == .001 ? 10 : 30),
    );
    final plan = await CampusArrivalPlanner(router)
        .plan(data, -.01, 0, 'building', accuracyMeters: 5);
    expect(router.calls, hasLength(2));
    expect(plan.routes.first.entrance.id, 'gate-b');
    expect(plan.routes, hasLength(2));
    final best = plan.routes.first;
    expect(
      best.route.duration,
      closeTo(30 + best.interior.durationSeconds, 1e-8),
    );
    expect(
      best.route.distance,
      closeTo(1000 + best.interior.route.distanceMeters, 1e-8),
    );
    expect(best.route.coordinates, [
      [0.0, -.01],
      [.002, 0.0],
      [.0021, 0.0],
    ]);
    expect(
      best.interior.originAccess,
      isNull,
    ); // No inventa un edificio para el acceso al campus.
  });
  test('consulta únicamente entradas conectadas y respeta sentidos y puertas deshabilitadas', () async {
    final router = FakeExterior((_, lon) async => exterior(lon));
    final plan = await CampusArrivalPlanner(router)
        .plan(network(blockA: true), -.01, 0, 'building', accuracyMeters: 5);
    expect(router.calls, [
      [.002, 0.0],
    ]);
    expect(plan.notices.single, contains('no tiene una conexión'));
    router.calls.clear();
    final reverse = await CampusArrivalPlanner(router)
        .plan(network(reverseB: true), -.01, 0, 'building', accuracyMeters: 5);
    expect(reverse.routes.every((r) => r.entrance.id == 'gate-a'), isTrue);
    router.calls.clear();
    await expectLater(
      CampusArrivalPlanner(router).plan(
        network(disableDoor: true),
        -.01,
        0,
        'building',
        accuracyMeters: 5,
      ),
      throwsA(isA<DirectionsException>()),
    );
    expect(router.calls, isEmpty);
  });
  test('rechaza huecos exteriores, conserva otra entrada válida y no agrega rectas', () async {
    final router = FakeExterior(
      (_, lon) async => exterior(lon, endLon: lon == .001 ? .0011 : lon),
    );
    final plan = await CampusArrivalPlanner(router)
        .plan(network(), -.01, 0, 'building', accuracyMeters: 5);
    expect(plan.routes.every((r) => r.entrance.id == 'gate-b'), isTrue);
    expect(plan.notices.single, contains('unión artificial'));
    final invalid = FakeExterior(
      (_, lon) async => exterior(lon, endLon: lon + .0001),
    );
    await expectLater(
      CampusArrivalPlanner(invalid)
          .plan(network(), -.01, 0, 'building', accuracyMeters: 5),
      throwsA(
        isA<DirectionsException>().having(
          (e) => e.message,
          'mensaje',
          contains('continua'),
        ),
      ),
    );
  });
  test(
    'tolera redondeo submétrico sin duplicar la entrada ni sus coordenadas',
    () async {
      final router = FakeExterior(
        (_, lon) async => exterior(lon, endLon: lon + .000001),
      );
      final plan = await CampusArrivalPlanner(router)
          .plan(network(), -.01, 0, 'building', accuracyMeters: 5);
      for (final route in plan.routes) {
        expect(route.route.coordinates[1], [
          route.entrance.longitude,
          route.entrance.latitude,
        ]);
        expect(
          route.route.coordinates.length,
          route.interior.route.coordinates.length + 1,
        );
      }
    },
  );
  test(
    'fallos del proveedor y rutas malformadas no simulan una conexión válida',
    () async {
      for (final bad in [
        FakeExterior(
          (_, _) async => throw const DirectionsException('Sin conexión'),
        ),
        FakeExterior(
          (_, _) async => const WalkingRoute(
            [
              [0, 0],
              [1, 0],
            ],
            -1,
            1,
          ),
        ),
        FakeExterior(
          (_, _) async => const WalkingRoute(
            [
              [0, 0],
            ],
            1,
            1,
          ),
        ),
      ]) {
        await expectLater(
          CampusArrivalPlanner(bad)
              .plan(network(), -.01, 0, 'building', accuracyMeters: 5),
          throwsA(isA<DirectionsException>()),
        );
      }
    },
  );
  test('GPS impreciso no consulta el proveedor; transición requiere proximidad y precisión', () async {
    final router = FakeExterior((_, lon) async => exterior(lon));
    for (final accuracy in [21.0, double.nan, -1.0]) {
      await expectLater(
        CampusArrivalPlanner(router)
            .plan(network(), -.01, 0, 'building', accuracyMeters: accuracy),
        throwsA(isA<DirectionsException>()),
      );
    }
    expect(router.calls, isEmpty);
    final gate = network().graph.nodes['gate-a']!;
    expect(canTransitionAtEntrance(gate, 0, .00101, 5), isTrue);
    expect(canTransitionAtEntrance(gate, 0, .0011, 5), isFalse);
    expect(canTransitionAtEntrance(gate, 0, .001, 25), isFalse);
  });
  test('sala conserva destino interior; ausencia de datos conserva puerta y aviso disponible', () async {
    final router = FakeExterior((_, lon) async => exterior(lon));
    final plan = await CampusArrivalPlanner(router).plan(
      network(withRoom: true),
      -.01,
      0,
      'building',
      accuracyMeters: 5,
      roomId: 'real-room',
    );
    expect(plan.routes.first.interior.interiorAvailable, isTrue);
    expect(plan.routes.first.interior.route.nodes.last.roomId, 'real-room');
    final fallback = await CampusArrivalPlanner(router).plan(
      network(),
      -.01,
      0,
      'building',
      accuracyMeters: 5,
      roomId: 'missing',
    );
    expect(fallback.routes.first.interior.interiorAvailable, isFalse);
    expect(fallback.routes.first.interior.destination.buildingId, 'building');
  });
  test('motor desde nodo real respeta campus, ciclo y accesibilidad', () {
    final data = network();
    expect(
      () => data.alternativesFromCampusEntrance('door', 'building'),
      throwsArgumentError,
    );
    expect(
      () => data.alternativesFromCampusEntrance('unknown', 'building'),
      throwsArgumentError,
    );
    final result = data.alternativesFromCampusEntrance(
      'gate-a',
      'building',
      accessibleOnly: true,
    );
    expect(result.routes, isNotEmpty);
    for (final route in result.routes) {
      expect(
        route.route.nodes.map((n) => n.id).toSet().length,
        route.route.nodes.length,
      );
    }
    final inaccessible = CampusNavigationData(
      campusId: 'c',
      version: 1,
      graph: CampusGraph(data.graph.nodes.values, [
        for (final e in data.graph.edges)
          GraphEdge(
            from: e.from,
            to: e.to,
            costMeters: e.costMeters,
            accessible: false,
          ),
      ]),
      accesses: data.accesses,
    );
    expect(
      inaccessible
          .alternativesFromCampusEntrance(
            'gate-a',
            'building',
            accessibleOnly: true,
          )
          .routes,
      isEmpty,
    );
  });
}
