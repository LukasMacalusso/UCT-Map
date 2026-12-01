import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uct_map/application/navigation/campus_graph.dart';
import 'package:uct_map/application/navigation/graph_editor_draft.dart';
import 'package:uct_map/application/navigation/yen_paths.dart';
import 'package:uct_map/data/services/campus_arrival_planner.dart';
import 'package:uct_map/data/services/recent_position.dart';
import 'package:uct_map/domain/entities/building.dart';

import 'campus_arrival_planner_test.dart' show FakeExterior, exterior, network;
import 'graph_editor_draft_test.dart' show example, boundary;

// Toda esta geometría es sintética y existe exclusivamente en pruebas.
const building3 = Building(
  id: '3',
  campusId: 'c',
  name: 'Edificio 3',
  floorsCount: 1,
  latitude: .004,
  longitude: .004,
);
const building10 = Building(
  id: '10',
  campusId: 'c',
  name: 'Edificio 10',
  floorsCount: 1,
  latitude: .005,
  longitude: .005,
);
Position position(DateTime time, {double accuracy = 5}) => Position(
  latitude: 0,
  longitude: 0,
  timestamp: time,
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  test('fuera del campus elige la entrada más cercana conectada, no la ruta exterior', () {
    final data = network();
    final a = data.routesFromNearestEntrance(-.01, 0, 'building');
    expect(a.routes.first.originNode.id, 'gate-a');
    expect(a.routes.first.route.coordinates.first, [.001, 0.0]);
    expect(a.routes.first.route.distanceMeters, lessThan(200));
    expect(
      data
          .routesFromNearestEntrance(-.01, .002, 'building')
          .routes
          .first
          .originNode
          .id,
      'gate-b',
    );
    expect(
      network(blockA: true)
          .routesFromNearestEntrance(-.01, 0, 'building')
          .routes
          .first
          .originNode
          .id,
      'gate-b',
    );
    expect(
      network(disableDoor: true)
          .routesFromNearestEntrance(-.01, 0, 'building')
          .routes,
      isEmpty,
    );
  });
  test(
    'desde una entrada conserva sala y la alternativa por falta de interiores',
    () {
      final indoor = network(withRoom: true)
          .routesFromNearestEntrance(-.01, 0, 'building', roomId: 'real-room')
          .routes
          .first;
      expect(indoor.interiorAvailable, isTrue);
      expect(indoor.route.nodes.last.roomId, 'real-room');
      final fallback = network()
          .routesFromNearestEntrance(-.01, 0, 'building', roomId: 'real-room')
          .routes
          .first;
      expect(fallback.interiorAvailable, isFalse);
      expect(fallback.route.nodes.last.type, 'buildingEntrance');
    },
  );

  test(
    'dos nodos admiten tres trazados, conservan IDs, distancias y alternativas',
    () {
      final d = example(),
          a = d.nodes.first['id'] as String,
          b = d.nodes.last['id'] as String;
      d.connect(
        a,
        b,
        geometry: [
          [.0015, .0015],
        ],
      );
      d.connect(
        a,
        b,
        geometry: [
          [.0015, .0005],
        ],
      );
      expect(d.nodes.length, 2);
      expect(d.edges.length, 3);
      expect(d.edges.map((e) => e['id']).toSet().length, 3);
      final restored = GraphEditorDraft.fromSource(d.encode());
      final result = restored.navigation.alternativesBetweenBuildings(
        '3',
        '10',
      );
      expect(result.routes.length, 3);
      expect(
        result.routes.first.accessRoute.route.distanceMeters,
        lessThan(result.routes.last.accessRoute.route.distanceMeters),
      );
      expect(result.routes.map((r) => r.edgeIndexes.single).toSet().length, 3);
      expect(
        restored
            .validate(buildingIds: {'3', '10'}, rooms: {}, boundary: boundary)
            .errors,
        isEmpty,
      );
    },
  );
  test('rechaza trazo repetido aun agregando un punto colineal; permite curva distinta', () {
    final d = example(),
        a = d.nodes.first['id'] as String,
        b = d.nodes.last['id'] as String;
    expect(
      () => d.connect(
        a,
        b,
        geometry: [
          [.0015, .001],
        ],
      ),
      throwsFormatException,
    );
    expect(() => d.connect(b, a), throwsFormatException);
    d.connect(
      a,
      b,
      geometry: [
        [.0015, .0015],
      ],
    );
    d.undo();
    expect(d.edges.length, 1);
    d.redo();
    expect(d.edges.length, 2);
    d.deleteEdge(d.edges.last['id'] as String);
    expect(d.edges.length, 1);
  });
  test('dividir uno de los caminos paralelos no altera los otros', () {
    final d = example(),
        a = d.nodes.first['id'] as String,
        b = d.nodes.last['id'] as String;
    final curve = d.connect(
      a,
      b,
      geometry: [
        [.0015, .0015],
      ],
    );
    final straight = d.edges.first['id'];
    d.splitEdge(curve, .0015, .0015);
    expect(d.edges.length, 3);
    expect(d.edges.any((e) => e['id'] == straight), isTrue);
    expect(
      d.navigation.alternativesBetweenBuildings('3', '10').routes.length,
      2,
    );
  });
  test(
    'referencias centrales resuelven accesos sin crear radios interiores',
    () {
      final d = example();
      final from = d.addBuildingReference(building3),
          to = d.addBuildingReference(building10);
      final before = d.edges.length;
      final result = d.navigation.previewNodeRoutes(from, to);
      expect(
        result.routes.single.route.nodes.map((n) => n.type),
        everyElement('buildingEntrance'),
      );
      expect(result.routes.single.route.coordinates.first, isNot([.004, .004]));
      expect(d.edges.length, before);
      expect(
        d
            .validate(buildingIds: {'3', '10'}, rooms: {}, boundary: boundary)
            .warnings
            .any((s) => s.contains('aislados')),
        isFalse,
      );
      expect(
        () => d.connect(from, d.nodes.first['id'] as String),
        throwsFormatException,
      );
      expect(() => d.moveNode(from, .006, .006), throwsFormatException);
      expect(() => d.addBuildingReference(building3), throwsFormatException);
    },
  );
  test('referencia sin accesos no produce recorrido artificial', () {
    final d = GraphEditorDraft.empty('c');
    final a = d.addBuildingReference(building3),
        b = d.addBuildingReference(building10);
    expect(d.navigation.previewNodeRoutes(a, b).routes, isEmpty);
  });
  test('sentidos inversos independientes son válidos; solapamiento bidireccional no', () {
    final g = CampusGraph([
      const GraphNode(
        id: 'a',
        campusId: 'c',
        latitude: 0,
        longitude: 0,
        type: 'walkway',
      ),
      const GraphNode(
        id: 'b',
        campusId: 'c',
        latitude: 0,
        longitude: .001,
        type: 'walkway',
      ),
    ], []);
    const a = GraphEdge(
      from: 'a',
      to: 'b',
      costMeters: 100,
      bidirectional: false,
    );
    const b = GraphEdge(
      from: 'b',
      to: 'a',
      costMeters: 100,
      bidirectional: false,
    );
    expect(duplicatePhysicalDirection(g, a, b), isFalse);
    expect(
      duplicatePhysicalDirection(
        g,
        a,
        const GraphEdge(from: 'b', to: 'a', costMeters: 100),
      ),
      isTrue,
    );
  });
  test(
    'Yen distingue aristas paralelas, evita ciclos y ordena por costo total',
    () {
      final result = yenPaths(
        [
          const RouteArc(1, 'a', 'b', 1, 0),
          const RouteArc(2, 'a', 'b', 2, 1),
          const RouteArc(3, 'b', 'c', 1, 2),
          const RouteArc(4, 'b', 'a', 0, 3),
          const RouteArc(5, 'a', 'c', 4, 4),
        ],
        'a',
        'c',
        limit: 3,
        maxExpansions: 1000,
        distinct: (_, _) => true,
      );
      expect(result.paths.map((p) => p.seconds), [2, 3, 4]);
      for (final p in result.paths) {
        expect(p.nodes.toSet().length, p.nodes.length);
      }
      expect(result.truncated, isFalse);
    },
  );
  test('Yen limita el trabajo y representa desconexión sin rutas falsas', () {
    final arcs = [
      const RouteArc(1, 'a', 'b', 1, 0),
      const RouteArc(2, 'b', 'c', 1, 1),
    ];
    expect(
      yenPaths(
        arcs,
        'a',
        'c',
        limit: 3,
        maxExpansions: 1,
        distinct: (_, _) => true,
      ).truncated,
      isTrue,
    );
    expect(
      yenPaths(
        arcs,
        'a',
        'missing',
        limit: 3,
        maxExpansions: 100,
        distinct: (_, _) => true,
      ).paths,
      isEmpty,
    );
  });
  test('GPS reutiliza hasta 15 segundos, comparte solicitud y descarta lecturas imprecisas', () async {
    var now = DateTime.utc(2026);
    final cache = RecentPosition(now: () => now);
    var calls = 0;
    final pending = Completer<Position>();
    Future<Position> load() {
      calls++;
      return pending.future;
    }

    final a = cache.get(load), b = cache.get(load);
    expect(calls, 1);
    pending.complete(position(now));
    await Future.wait([a, b]);
    now = now.add(const Duration(seconds: 15));
    await cache.get(load);
    expect(calls, 1);
    now = now.add(const Duration(seconds: 1));
    expect(cache.cached(), isNull);
    expect(cache.cached(maximumAge: const Duration(seconds: 60)), isNotNull);
    cache.record(position(now, accuracy: 50));
    expect(cache.cached(), isNull);
    cache.clear();
    expect(cache.cached(maximumAge: const Duration(seconds: 60)), isNull);
  });
  test('una respuesta GPS antigua no se utiliza para navegar', () async {
    final now = DateTime.utc(2026),
        cache = RecentPosition(now: () => DateTime.utc(2026));
    await expectLater(
      cache.get(
        () async => position(now.subtract(const Duration(seconds: 20))),
      ),
      throwsStateError,
    );
    expect(cache.cached(), isNull);
  });

  test('un fallo GPS no queda cacheado y permite reintentar', () async {
    final now = DateTime.now(), cache = RecentPosition();
    await expectLater(
      cache.get(() => Future.error(StateError('GPS'))),
      throwsStateError,
    );
    expect(await cache.get(() async => position(now)), isA<Position>());
  });
  test('ruta exterior se emite antes de terminar otro acceso y luego ordena por tiempo total', () async {
    final a = Completer<void>(), b = Completer<void>();
    final router = FakeExterior((_, lon) async {
      await (lon == .001 ? a : b).future;
      return exterior(lon, duration: lon == .001 ? 50 : 1);
    });
    final received = <CampusArrivalPlan>[];
    final first = Completer<void>();
    final done = Completer<void>();
    final sub = CampusArrivalPlanner(router)
        .plans(network(), -.01, 0, 'building', accuracyMeters: 5)
        .listen(
          (p) {
            received.add(p);
            if (!first.isCompleted) first.complete();
          },
          onError: done.completeError,
          onDone: done.complete,
        );
    a.complete();
    await first.future;
    expect(b.isCompleted, isFalse);
    expect(received.first.comparing, isTrue);
    expect(received.first.routes.single.entrance.id, 'gate-a');
    b.complete();
    await done.future;
    expect(received.last.comparing, isFalse);
    expect(received.last.routes.first.entrance.id, 'gate-b');
    await sub.cancel();
  });
}
