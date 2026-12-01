import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/graph_editor_draft.dart';
import 'package:uct_map/domain/entities/room.dart';

// Coordenadas sintéticas: nunca se incorporan a assets de navegación.
const boundary = <List<double>>[
  [0, 0],
  [.01, 0],
  [.01, .01],
  [0, .01],
  [0, 0],
];
GraphEditorDraft example() {
  final draft = GraphEditorDraft.empty('c');
  final a = draft.addNode(.001, .001), b = draft.addNode(.001, .002);
  draft.updateNode(
    a,
    {'type': 'buildingEntrance', 'buildingId': '3'},
    access: {
      'name': 'Salida 3',
      'canEnter': true,
      'canExit': true,
      'enabled': true,
      'accessible': true,
    },
  );
  draft.updateNode(
    b,
    {'type': 'buildingEntrance', 'buildingId': '10'},
    access: {
      'name': 'Entrada 10',
      'canEnter': true,
      'canExit': true,
      'enabled': true,
      'accessible': true,
    },
  );
  draft.connect(a, b);
  return draft;
}

void main() {
  test(
    'movimiento actualiza distancia curva y acceso; deshacer/rehacer y cascada',
    () {
      final d = example();
      final first = d.nodes.first['id'] as String;
      final distance = d.navigation.graph.edges.single.costMeters;
      d.moveNode(first, .001, .0005);
      expect(d.navigation.graph.edges.single.costMeters, greaterThan(distance));
      expect(d.navigation.accesses.first.longitude, .0005);
      d.undo();
      expect(
        d.navigation.graph.edges.single.costMeters,
        closeTo(distance, .01),
      );
      d.redo();
      expect(d.navigation.accesses.first.longitude, .0005);
      d.deleteNode(first);
      expect(d.edges, isEmpty);
      expect(d.accesses, hasLength(1));
      d.undo();
      expect(d.edges, hasLength(1));
      expect(d.accesses, hasLength(2));
    },
  );
  test('dividir geometría curva conserva distancia y sentido', () {
    final d = GraphEditorDraft.empty('c');
    final a = d.addNode(.001, .001), b = d.addNode(.002, .003);
    final edge = d.connect(
      a,
      b,
      geometry: [
        [.002, .001],
        [.002, .002],
      ],
    );
    d.updateEdge(edge, {'bidirectional': false, 'accessible': true});
    final before = d.navigation.graph.edges.single.costMeters;
    d.splitEdge(edge, .0015, .002);
    expect(d.nodes, hasLength(3));
    expect(d.edges, hasLength(2));
    expect(
      d.navigation.graph.edges.fold<double>(0, (n, e) => n + e.costMeters),
      closeTo(before, .02),
    );
    expect(d.navigation.graph.shortestPath(b, a), isNull);
    expect(d.navigation.graph.shortestPath(a, b)!.coordinates.length, 5);
  });
  test('JSON versionado, nombres y descripción; importación reversible y aislada por campus', () {
    final d = example();
    d.updateEdge(d.edges.single['id'] as String, {
      'description': 'Solo peatonal',
    });
    final clone = GraphEditorDraft.fromSource(d.encode());
    expect(clone.navigation.graph.edges.single.description, 'Solo peatonal');
    final before = clone.encode();
    expect(
      () => clone.importSource(GraphEditorDraft.empty('other').encode()),
      throwsFormatException,
    );
    expect(() => clone.importSource('{malformed'), throwsFormatException);
    final invalid = jsonDecode(before) as Map<String, dynamic>;
    invalid['formatVersion'] = 2;
    expect(
      () => clone.importSource(jsonEncode(invalid)),
      throwsFormatException,
    );
    invalid['formatVersion'] = 1;
    (invalid['nodes'] as List).add((invalid['nodes'] as List).first);
    expect(
      () => clone.importSource(jsonEncode(invalid)),
      throwsFormatException,
    );
    expect(clone.encode(), before);
    clone.importSource(GraphEditorDraft.empty('c').encode());
    expect(clone.nodes, isEmpty);
    clone.undo();
    expect(clone.encode(), before);
  });
  test(
    'valida campus, laguna, edificios, componentes y distancias manipuladas',
    () {
      final d = example();
      GraphValidation validate({List<List<List<double>>> water = const []}) =>
          d.validate(
            buildingIds: {'3', '10'},
            rooms: {},
            boundary: boundary,
            water: water,
          );
      expect(validate().canActivate, isTrue);
      d.addNode(.005, .005);
      expect(validate().warnings.any((s) => s.contains('aislados')), isTrue);
      d.moveNode(d.nodes.last['id'] as String, .02, .02);
      expect(validate().canActivate, isFalse);
      d.undo();
      expect(
        validate(
          water: [
            [
              [.0014, .0009],
              [.0016, .0009],
              [.0016, .0011],
              [.0014, .0011],
              [.0014, .0009],
            ],
          ],
        ).errors.any((e) => e.contains('agua')),
        isTrue,
      );
      final raw = jsonDecode(d.encode()) as Map<String, dynamic>;
      (raw['edges'] as List).first['costMeters'] = 1;
      final manipulated = GraphEditorDraft.fromSource(jsonEncode(raw));
      expect(
        manipulated
            .validate(buildingIds: {'3', '10'}, rooms: {}, boundary: boundary)
            .errors
            .any((e) => e.contains('Distancia')),
        isTrue,
      );
      expect(
        d
            .validate(buildingIds: {'3'}, rooms: {}, boundary: boundary)
            .errors
            .any((e) => e.contains('desconocido')),
        isTrue,
      );
      expect(
        d
            .validate(buildingIds: {'3', '10'}, rooms: {}, boundary: [])
            .canActivate,
        isFalse,
      );
    },
  );
  test(
    'sala real conserva edificio/piso y requiere un acceso interior conectado',
    () {
      final d = example();
      final entrance = d.nodes.last['id'] as String;
      final room = d.addNode(.001, .0021);
      d.updateNode(room, {
        'type': 'room',
        'buildingId': '10',
        'roomId': 'r',
        'floor': 2,
      });
      d.updateNode(
        entrance,
        {'type': 'buildingEntrance', 'buildingId': '10', 'floor': 2},
        access: {
          'name': 'Entrada',
          'canEnter': true,
          'canExit': true,
          'enabled': true,
          'accessible': false,
        },
      );
      final edge = d.connect(entrance, room);
      d.updateEdge(edge, {'type': 'corridor'});
      final report = d.validate(
        buildingIds: {'3', '10'},
        rooms: {
          'r': const Room(
            id: 'r',
            buildingId: '10',
            categoryId: 'cat',
            name: 'Sala real',
            floor: 2,
          ),
        },
        boundary: boundary,
      );
      expect(report.canActivate, isTrue);
      expect(
        d.navigation.routeBuildings('3', '10', roomId: 'r')!.interiorAvailable,
        isTrue,
      );
      final alternatives = d.navigation
          .alternativesBetweenBuildings('3', '10', roomId: 'r')
          .routes;
      expect(alternatives.first.accessRoute.route.nodes.last.roomId, 'r');
      expect(alternatives.first.accessRoute.interiorAvailable, isTrue);
      final gps = d.navigation.alternativesFromLocation(
        .001,
        .0015,
        '10',
        roomId: 'r',
        accuracyMeters: 1,
        segmentAccessConfirmed: true,
      );
      expect(gps!.result.routes.first.accessRoute.route.nodes.last.roomId, 'r');
      expect(
        d.navigation
            .alternativesBetweenBuildings('3', '10', roomId: 'missing')
            .routes
            .first
            .accessRoute
            .interiorAvailable,
        isFalse,
      );

      expect(
        d.navigation
            .routeBuildings('3', '10', roomId: 'missing')!
            .interiorAvailable,
        isFalse,
      );
    },
  );
  test('atajo 3→10, múltiples accesos, alternativas y caminos bloqueados', () {
    final d = example();
    final a = d.nodes.first['id'] as String, b = d.nodes.last['id'] as String;
    final mid = d.addNode(.002, .0015);
    d.connect(a, mid);
    d.connect(mid, b);
    final routes = d.navigation.alternativesBetweenBuildings('3', '10').routes;
    expect(routes, hasLength(2));
    expect(
      routes.first.accessRoute.route.distanceMeters,
      lessThan(routes.last.accessRoute.route.distanceMeters),
    );
    expect(
      routes.first.durationSeconds,
      closeTo(routes.first.accessRoute.route.distanceMeters / 1.3, .001),
    );
    d.updateEdge(d.edges.first['id'] as String, {'enabled': false});
    expect(
      d.navigation.alternativesBetweenBuildings('3', '10').routes,
      hasLength(1),
    );
    d.updateEdge(d.edges.last['id'] as String, {'enabled': false});
    expect(
      d.navigation.alternativesBetweenBuildings('3', '10').routes,
      isEmpty,
    );
  });
  test(
    'rechaza referencias duplicadas/ajenas y un grafo sin caminos habilitados',
    () {
      final d = example();
      final before = d.encode();
      final edge = d.edges.single['id'] as String;
      expect(
        () => d.connect(
          d.nodes.first['id'] as String,
          d.nodes.last['id'] as String,
        ),
        throwsFormatException,
      );
      final raw = jsonDecode(before) as Map<String, dynamic>;
      (raw['nodes'] as List).last['campusId'] = 'other';
      expect(() => d.importSource(jsonEncode(raw)), throwsFormatException);
      expect(d.encode(), before);
      d.updateEdge(edge, {'enabled': false});
      expect(
        d
            .validate(buildingIds: {'3', '10'}, rooms: {}, boundary: boundary)
            .errors
            .any((e) => e.contains('habilitados')),
        isTrue,
      );
      d.undo();
      d.updateEdge(edge, {'type': 'shortcut'});
      expect(
        d.navigation.alternativesFromLocation(
          .001,
          .0015,
          '10',
          accuracyMeters: 1,
          segmentAccessConfirmed: true,
        ),
        isNotNull,
      );
    },
  );
}
