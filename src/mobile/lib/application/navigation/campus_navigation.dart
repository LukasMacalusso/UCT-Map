import 'dart:convert';
import 'dart:math' as math;

import 'campus_graph.dart';
import 'yen_paths.dart';

class BuildingAccess {
  const BuildingAccess({
    required this.id,
    required this.campusId,
    required this.buildingId,
    required this.name,
    required this.nodeId,
    required this.latitude,
    required this.longitude,
    this.floor,
    this.kind = 'secondary',
    this.canEnter = true,
    this.canExit = true,
    this.enabled = true,
    this.accessible = false,
  });
  final String id, campusId, buildingId, name, nodeId;
  final String kind;
  final double latitude, longitude;
  final int? floor;
  final bool canEnter, canExit, enabled, accessible;

  factory BuildingAccess.fromJson(Map<String, dynamic> json) {
    const supported = {
      'id',
      'campusId',
      'buildingId',
      'name',
      'nodeId',
      'latitude',
      'longitude',
      'floor',
      'kind',
      'canEnter',
      'canExit',
      'enabled',
      'accessible',
    };
    if (json.keys.any((key) => !supported.contains(key))) {
      throw const FormatException(
        'Un acceso contiene propiedades no admitidas; revisa sus restricciones antes de importarlo.',
      );
    }
    return BuildingAccess(
      id: json['id'] as String,
      campusId: json['campusId'] as String,
      buildingId: json['buildingId'] as String,
      name: json['name'] as String,
      nodeId: json['nodeId'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      floor: (json['floor'] as num?)?.toInt(),
      kind: json['kind'] as String? ?? 'secondary',
      canEnter: json['canEnter'] as bool? ?? false,
      canExit: json['canExit'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? false,
      accessible: json['accessible'] as bool? ?? false,
    );
  }
  Map<String, dynamic> toJson() => {
    'id': id,
    'campusId': campusId,
    'buildingId': buildingId,
    'name': name,
    'nodeId': nodeId,
    'latitude': latitude,
    'longitude': longitude,
    if (floor != null) 'floor': floor,
    'kind': kind,
    'canEnter': canEnter,
    'canExit': canExit,
    'enabled': enabled,
    'accessible': accessible,
  };
}

class AccessRoute {
  const AccessRoute(
    this.route,
    this.origin,
    this.destination, {
    this.interiorAvailable = false,
  });
  final GraphRoute route;
  final BuildingAccess origin, destination;
  final bool interiorAvailable;
}

class LocationAccessRoute {
  const LocationAccessRoute(this.route, this.destination, this.projection);
  final GraphRoute route;
  final BuildingAccess destination;
  final SegmentProjection projection;
}

class WalkingOptions {
  const WalkingOptions({
    this.speedMetersPerSecond = 1.3,
    this.stairsPenaltySeconds = 15,
    this.floorPenaltySeconds = 8,
    this.maximumSharedFraction = 0.8,
    this.maxExpansions = 20000,
  });
  final double speedMetersPerSecond, stairsPenaltySeconds, floorPenaltySeconds;
  final double maximumSharedFraction;
  final int maxExpansions;
}

class RouteAlternative {
  const RouteAlternative(
    this.accessRoute,
    this.durationSeconds,
    this.edgeIndexes,
    this.segmentTypes,
  );
  final AccessRoute accessRoute;
  final double durationSeconds;
  final List<int> edgeIndexes;
  final List<String> segmentTypes;
}

class AlternativesResult {
  const AlternativesResult(this.routes, {this.truncated = false});
  final List<RouteAlternative> routes;
  final bool truncated;
}

class ProjectedAlternatives {
  const ProjectedAlternatives(this.projection, this.result);
  final SegmentProjection projection;
  final AlternativesResult result;
}

/// Alternativa desde un nodo real; no representa una entrada del campus como edificio.
class NodeRouteAlternative {
  const NodeRouteAlternative(
    this.route,
    this.originNode,
    this.destination,
    this.durationSeconds,
    this.edgeIndexes,
    this.segmentTypes, {
    this.interiorAvailable = false,
    this.originAccess,
  });
  final GraphRoute route;
  final GraphNode originNode;
  final BuildingAccess destination;
  final BuildingAccess? originAccess;
  final bool interiorAvailable;
  final double durationSeconds;
  final List<int> edgeIndexes;
  final List<String> segmentTypes;
}

class NodeAlternativesResult {
  const NodeAlternativesResult(this.routes, {this.truncated = false});
  final List<NodeRouteAlternative> routes;
  final bool truncated;
}

class GraphAlternative {
  const GraphAlternative(
    this.route,
    this.durationSeconds,
    this.edgeIndexes,
    this.segmentTypes,
  );
  final GraphRoute route;
  final double durationSeconds;
  final List<int> edgeIndexes;
  final List<String> segmentTypes;
}

class GraphAlternativesResult {
  const GraphAlternativesResult(this.routes, {this.truncated = false});
  final List<GraphAlternative> routes;
  final bool truncated;
}

class _RouteStart {
  const _RouteStart(this.node, [this.access]);
  final GraphNode node;
  final BuildingAccess? access;
}

/// Archivo local explícito: no se publica ni sincroniza con otros dispositivos.
class CampusNavigationData {
  CampusNavigationData({
    required this.campusId,
    required this.version,
    required this.graph,
    required List<BuildingAccess> accesses,
  }) : accesses = List.unmodifiable(accesses) {
    if (campusId.isEmpty ||
        version < 1 ||
        graph.nodes.values.any((n) => n.campusId != campusId)) {
      throw const FormatException('Campus o versión inválidos');
    }
    const indoorTypes = {
      'room',
      'corridor',
      'staircase',
      'stairs',
      'elevator',
      'indoor',
    };
    final references = <String>{};
    for (final node in graph.nodes.values) {
      if (node.type == 'buildingReference' &&
          (node.buildingId == null ||
              node.buildingId!.isEmpty ||
              node.roomId != null ||
              node.floor != null ||
              !references.add(node.buildingId!))) {
        throw const FormatException(
          'Referencia de edificio inválida o duplicada',
        );
      }
      if (indoorTypes.contains(node.type.toLowerCase()) &&
          (node.buildingId == null || node.buildingId!.isEmpty)) {
        throw const FormatException('Nodo interior sin edificio asociado');
      }
    }
    for (final edge in graph.edges) {
      final from = graph.nodes[edge.from]!, to = graph.nodes[edge.to]!;
      if (from.type == 'buildingReference' || to.type == 'buildingReference') {
        throw const FormatException(
          'Una referencia de edificio no es un camino: asocia entradas reales al edificio.',
        );
      }

      final fromIndoor = indoorTypes.contains(from.type.toLowerCase());
      final toIndoor = indoorTypes.contains(to.type.toLowerCase());
      if ({'corridor', 'indoor'}.contains(edge.type.toLowerCase()) &&
          (from.buildingId == null ||
              from.buildingId != to.buildingId ||
              (!fromIndoor && from.type.toLowerCase() != 'buildingentrance') ||
              (!toIndoor && to.type.toLowerCase() != 'buildingentrance'))) {
        throw const FormatException(
          'Un pasillo debe conectar nodos interiores o accesos del mismo edificio.',
        );
      }
      if (fromIndoor || toIndoor) {
        final other = fromIndoor ? to : from;
        if ((!indoorTypes.contains(other.type.toLowerCase()) &&
                other.type.toLowerCase() != 'buildingentrance') ||
            from.buildingId == null ||
            from.buildingId != to.buildingId) {
          throw const FormatException(
            'Conexión interior sin acceso o edificio válido',
          );
        }
      }
    }
    final ids = <String>{};
    for (final access in this.accesses) {
      final node = graph.nodes[access.nodeId];
      if (!ids.add(access.id) ||
          access.id.isEmpty ||
          access.buildingId.isEmpty ||
          access.campusId != campusId ||
          node == null ||
          node.campusId != campusId ||
          node.type.toLowerCase() != 'buildingentrance' ||
          node.buildingId != access.buildingId ||
          !access.latitude.isFinite ||
          !access.longitude.isFinite ||
          access.latitude.abs() > 90 ||
          access.longitude.abs() > 180 ||
          haversineMeters(
                access.latitude,
                access.longitude,
                node.latitude,
                node.longitude,
              ) >
              1) {
        throw const FormatException('Acceso inválido o no asociado a su nodo');
      }
    }
  }
  final String campusId;
  final int version;
  final _searchCache = <String, GraphAlternativesResult>{};
  final CampusGraph graph;
  final List<BuildingAccess> accesses;

  factory CampusNavigationData.decode(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    if ((data['formatVersion'] ?? 1) != 1) {
      throw const FormatException('Versión de formato no compatible');
    }
    return CampusNavigationData(
      campusId: data['campusId'] as String,
      version: data['version'] as int,
      graph: CampusGraph.fromJson(data),
      accesses: (data['accesses'] as List<dynamic>)
          .map((a) => BuildingAccess.fromJson(a as Map<String, dynamic>))
          .toList(),
    );
  }
  String encode() => const JsonEncoder.withIndent('  ').convert({
    'campusId': campusId,
    'version': version,
    'nodes': graph.nodes.values
        .map(
          (n) => {
            'id': n.id,
            'campusId': n.campusId,
            'latitude': n.latitude,
            'longitude': n.longitude,
            'type': n.type,
            if (n.name != null) 'name': n.name,
            if (n.buildingId != null) 'buildingId': n.buildingId,
            if (n.roomId != null) 'roomId': n.roomId,
            if (n.floor != null) 'floor': n.floor,
            if (n.accessible != null) 'accessible': n.accessible,
          },
        )
        .toList(),
    'edges': graph.edges
        .map(
          (e) => {
            if (e.id != null) 'id': e.id,
            if (e.description != null) 'description': e.description,
            'from': e.from,
            'to': e.to,
            'costMeters': e.costMeters,
            'bidirectional': e.bidirectional,
            'accessible': e.accessible,
            'enabled': e.enabled,
            'type': e.type,
            'penaltySeconds': e.penaltySeconds,
            'geometry': e.geometry,
          },
        )
        .toList(),
    'accesses': accesses.map((a) => a.toJson()).toList(),
  });

  bool canTraverse(
    GraphNode from,
    GraphNode to,
    GraphEdge edge, {
    bool accessibleOnly = false,
  }) => _canTraverse(from, to, edge, accessibleOnly: accessibleOnly);

  AccessRoute? routeBuildings(
    String fromBuilding,
    String toBuilding, {
    bool accessibleOnly = false,
    String? roomId,
  }) {
    final origins = accesses.where(
      (a) =>
          a.buildingId == fromBuilding &&
          a.enabled &&
          a.canExit &&
          (!accessibleOnly || a.accessible),
    );
    final destinations = accesses.where(
      (a) =>
          a.buildingId == toBuilding &&
          a.enabled &&
          a.canEnter &&
          (!accessibleOnly || a.accessible),
    );
    AccessRoute? bestRoom, bestEntry;
    for (final origin in origins) {
      for (final destination in destinations) {
        final exterior = graph.shortestPath(
          origin.nodeId,
          destination.nodeId,
          accessibleOnly: accessibleOnly,
          canTraverse: (from, to, edge) =>
              _canTraverse(from, to, edge, accessibleOnly: accessibleOnly),
        );
        if (exterior != null &&
            (bestEntry == null ||
                exterior.distanceMeters < bestEntry.route.distanceMeters)) {
          bestEntry = AccessRoute(exterior, origin, destination);
        }
        if (roomId == null) continue;
        for (final room in graph.nodes.values.where(
          (n) => n.roomId == roomId && n.buildingId == toBuilding,
        )) {
          if (exterior == null) continue;
          final interior = graph.shortestPath(
            destination.nodeId,
            room.id,
            accessibleOnly: accessibleOnly,
            canTraverse: (from, to, edge) =>
                _canTraverse(from, to, edge, accessibleOnly: accessibleOnly),
          );
          if (interior == null) continue;
          final route = GraphRoute(
            [...exterior.nodes, ...interior.nodes.skip(1)],
            exterior.distanceMeters + interior.distanceMeters,
            coordinates: [
              ...exterior.coordinates,
              ...interior.coordinates.skip(1),
            ],
          );
          if ((bestRoom == null ||
              route.distanceMeters < bestRoom.route.distanceMeters)) {
            bestRoom = AccessRoute(
              route,
              origin,
              destination,
              interiorAvailable: true,
            );
          }
        }
      }
    }
    return bestRoom ?? bestEntry;
  }

  /// Dijkstra + Yen: caminos simples por tiempo, con presupuesto compartido.
  /// Nunca crea aristas; solo usa conexiones registradas y autorizadas.
  AlternativesResult alternativesBetweenBuildings(
    String fromBuilding,
    String toBuilding, {
    bool accessibleOnly = false,
    String? roomId,
    int limit = 3,
    WalkingOptions options = const WalkingOptions(),
  }) {
    final origins = accesses
        .where(
          (a) =>
              a.buildingId == fromBuilding &&
              a.enabled &&
              a.canExit &&
              (!accessibleOnly || a.accessible),
        )
        .map((a) => _RouteStart(graph.nodes[a.nodeId]!, a))
        .toList();
    final result = _alternatives(
      origins,
      toBuilding,
      accessibleOnly: accessibleOnly,
      roomId: roomId,
      limit: limit,
      options: options,
    );
    return AlternativesResult(
      List.unmodifiable(
        result.routes.map(
          (r) => RouteAlternative(
            AccessRoute(
              r.route,
              r.originAccess!,
              r.destination,
              interiorAvailable: r.interiorAvailable,
            ),
            r.durationSeconds,
            r.edgeIndexes,
            r.segmentTypes,
          ),
        ),
      ),
      truncated: result.truncated,
    );
  }

  /// Vista previa desde la entrada más cercana que conecta con el destino.
  /// La ubicación exterior solo ordena las entradas; nunca crea un tramo GPS.
  NodeAlternativesResult routesFromNearestEntrance(
    double latitude,
    double longitude,
    String buildingId, {
    String? roomId,
    bool accessibleOnly = false,
  }) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw ArgumentError('Coordenadas inválidas');
    }
    final entrances =
        graph.nodes.values
            .where((n) => n.type.toLowerCase() == 'campusentrance')
            .toList()
          ..sort((a, b) {
            final distance =
                haversineMeters(
                  latitude,
                  longitude,
                  a.latitude,
                  a.longitude,
                ).compareTo(
                  haversineMeters(latitude, longitude, b.latitude, b.longitude),
                );
            return distance != 0 ? distance : a.id.compareTo(b.id);
          });
    for (final entrance in entrances) {
      final first = alternativesFromCampusEntrance(
        entrance.id,
        buildingId,
        roomId: roomId,
        accessibleOnly: accessibleOnly,
        limit: 1,
      );
      if (first.routes.isNotEmpty)
        return alternativesFromCampusEntrance(
          entrance.id,
          buildingId,
          roomId: roomId,
          accessibleOnly: accessibleOnly,
        );
    }
    return const NodeAlternativesResult([]);
  }

  NodeAlternativesResult alternativesFromCampusEntrance(
    String entranceId,
    String toBuilding, {
    bool accessibleOnly = false,
    String? roomId,
    int limit = 3,
    WalkingOptions options = const WalkingOptions(),
  }) {
    final entrance = graph.nodes[entranceId];
    if (entrance == null ||
        entrance.type.toLowerCase() != 'campusentrance' ||
        entrance.campusId != campusId) {
      throw ArgumentError('Selecciona un nodo de acceso al campus existente');
    }
    return _alternatives(
      [_RouteStart(entrance)],
      toBuilding,
      accessibleOnly: accessibleOnly,
      roomId: roomId,
      limit: limit,
      options: options,
    );
  }

  NodeAlternativesResult _alternatives(
    List<_RouteStart> origins,
    String toBuilding, {
    required bool accessibleOnly,
    String? roomId,
    required int limit,
    required WalkingOptions options,
  }) {
    if (!options.speedMetersPerSecond.isFinite ||
        options.speedMetersPerSecond <= 0 ||
        !options.stairsPenaltySeconds.isFinite ||
        options.stairsPenaltySeconds < 0 ||
        !options.floorPenaltySeconds.isFinite ||
        options.floorPenaltySeconds < 0 ||
        !options.maximumSharedFraction.isFinite ||
        options.maximumSharedFraction <= 0 ||
        options.maximumSharedFraction > 1 ||
        options.maxExpansions < 1 ||
        limit < 1 ||
        limit > 3) {
      throw ArgumentError('Opciones de navegación inválidas');
    }
    final destinations = accesses
        .where(
          (a) =>
              a.buildingId == toBuilding &&
              a.enabled &&
              a.canEnter &&
              (!accessibleOnly || a.accessible),
        )
        .toList();
    final roomTargets = roomId == null
        ? <GraphNode>[]
        : graph.nodes.values
              .where((n) => n.roomId == roomId && n.buildingId == toBuilding)
              .toList();
    final targets = roomTargets.isNotEmpty
        ? roomTargets
        : destinations.map((a) => graph.nodes[a.nodeId]!).toList();
    final result = _search(
      origins.map((a) => a.node).toList(),
      targets,
      accessibleOnly: accessibleOnly,
      limit: limit,
      options: options,
    );
    if (result.routes.isEmpty && roomTargets.isNotEmpty) {
      final fallback = _alternatives(
        origins,
        toBuilding,
        accessibleOnly: accessibleOnly,
        limit: limit,
        options: options,
      );
      return NodeAlternativesResult(
        fallback.routes,
        truncated: result.truncated || fallback.truncated,
      );
    }
    final routes = <NodeRouteAlternative>[];
    for (final path in result.routes) {
      final matching =
          destinations
              .where((a) => path.route.nodes.any((n) => n.id == a.nodeId))
              .toList()
            ..sort(
              (a, b) => path.route.nodes
                  .indexWhere((n) => n.id == b.nodeId)
                  .compareTo(
                    path.route.nodes.indexWhere((n) => n.id == a.nodeId),
                  ),
            );
      if (matching.isEmpty) continue;
      final start = origins.firstWhere(
        (a) => a.node.id == path.route.nodes.first.id,
      );
      routes.add(
        NodeRouteAlternative(
          path.route,
          start.node,
          matching.first,
          path.durationSeconds,
          path.edgeIndexes,
          path.segmentTypes,
          originAccess: start.access,
          interiorAvailable: roomTargets.isNotEmpty,
        ),
      );
    }
    return NodeAlternativesResult(
      List.unmodifiable(routes),
      truncated: result.truncated,
    );
  }

  NodeAlternativesResult alternativesFromNode(
    String nodeId,
    String buildingId, {
    bool accessibleOnly = false,
    String? roomId,
    int limit = 3,
    WalkingOptions options = const WalkingOptions(),
  }) {
    final node = graph.nodes[nodeId];
    if (node == null || node.type == 'buildingReference')
      throw ArgumentError('Selecciona un nodo transitable');
    return _alternatives(
      [_RouteStart(node)],
      buildingId,
      accessibleOnly: accessibleOnly,
      roomId: roomId,
      limit: limit,
      options: options,
    );
  }

  NodeAlternativesResult routesFromNearestOutdoorNode(
    double latitude,
    double longitude,
    String buildingId, {
    String? roomId,
    int limit = 3,
  }) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw ArgumentError('Coordenadas inválidas');
    }
    final nearby =
        [
          for (final node in graph.outdoorNodes(campusId))
            (
              node: node,
              distance: haversineMeters(
                latitude,
                longitude,
                node.latitude,
                node.longitude,
              ),
            ),
        ]..sort((a, b) {
          final distance = a.distance.compareTo(b.distance);
          return distance == 0 ? a.node.id.compareTo(b.node.id) : distance;
        });
    var truncated = false;
    for (final candidate in nearby) {
      final result = alternativesFromNode(
        candidate.node.id,
        buildingId,
        roomId: roomId,
        limit: limit,
      );
      truncated |= result.truncated;
      final routes = result.routes
          .where((route) => route.route.coordinates.length >= 2)
          .toList(growable: false);
      if (routes.isNotEmpty) {
        return NodeAlternativesResult(routes, truncated: truncated);
      }
    }
    return NodeAlternativesResult(const [], truncated: truncated);
  }

  /// Las referencias seleccionan edificios; nunca se dibujan radios ficticios.
  GraphAlternativesResult previewNodeRoutes(
    String fromId,
    String toId, {
    bool accessibleOnly = false,
    WalkingOptions options = const WalkingOptions(),
  }) {
    final from = graph.nodes[fromId], to = graph.nodes[toId];
    if (from == null || to == null) return const GraphAlternativesResult([]);
    List<GraphNode> resolve(GraphNode node, bool origin) =>
        node.type != 'buildingReference'
        ? [node]
        : [
            for (final a in accesses)
              if (a.buildingId == node.buildingId &&
                  a.enabled &&
                  (origin ? a.canExit : a.canEnter) &&
                  (!accessibleOnly || a.accessible))
                graph.nodes[a.nodeId]!,
          ];
    return _search(
      resolve(from, true),
      resolve(to, false),
      accessibleOnly: accessibleOnly,
      limit: 3,
      options: options,
    );
  }

  GraphAlternativesResult _search(
    List<GraphNode> origins,
    List<GraphNode> targets, {
    required bool accessibleOnly,
    required int limit,
    required WalkingOptions options,
  }) {
    if (!options.speedMetersPerSecond.isFinite ||
        options.speedMetersPerSecond <= 0 ||
        !options.stairsPenaltySeconds.isFinite ||
        options.stairsPenaltySeconds < 0 ||
        !options.floorPenaltySeconds.isFinite ||
        options.floorPenaltySeconds < 0 ||
        !options.maximumSharedFraction.isFinite ||
        options.maximumSharedFraction <= 0 ||
        options.maximumSharedFraction > 1 ||
        options.maxExpansions < 1 ||
        limit < 1 ||
        limit > 3)
      throw ArgumentError('Opciones de navegación inválidas');
    final cacheKey = jsonEncode([
      origins.map((n) => n.id).toList(),
      targets.map((n) => n.id).toList(),
      accessibleOnly,
      limit,
      options.speedMetersPerSecond,
      options.stairsPenaltySeconds,
      options.floorPenaltySeconds,
      options.maximumSharedFraction,
      options.maxExpansions,
    ]);
    final cached = _searchCache[cacheKey];
    if (cached != null) return cached;
    final source = Object(), sink = Object();
    var arcId = 0;
    final arcs = <RouteArc>[];
    for (var i = 0; i < graph.edges.length; i++) {
      final e = graph.edges[i];
      if (!e.enabled || (accessibleOnly && !e.accessible)) continue;
      final a = graph.nodes[e.from]!, b = graph.nodes[e.to]!;
      if (accessibleOnly && (a.accessible == false || b.accessible == false))
        continue;
      final floors = a.floor != null && b.floor != null
          ? (a.floor! - b.floor!).abs()
          : 0;
      final seconds =
          e.costMeters / options.speedMetersPerSecond +
          e.penaltySeconds +
          ({'stairs', 'staircase'}.contains(e.type.toLowerCase())
              ? options.stairsPenaltySeconds
              : 0) +
          floors * options.floorPenaltySeconds;
      if (_canTraverse(a, b, e, accessibleOnly: accessibleOnly))
        arcs.add(RouteArc(arcId++, a.id, b.id, seconds, i));
      if (e.bidirectional &&
          _canTraverse(b, a, e, accessibleOnly: accessibleOnly))
        arcs.add(RouteArc(arcId++, b.id, a.id, seconds, i));
    }
    for (final n in origins)
      if (n.type != 'buildingReference' &&
          (!accessibleOnly || n.accessible != false))
        arcs.add(RouteArc(arcId++, source, n.id, 0, -1));
    for (final n in targets)
      if (n.type != 'buildingReference' &&
          (!accessibleOnly || n.accessible != false))
        arcs.add(RouteArc(arcId++, n.id, sink, 0, -1));
    GraphAlternative convert(WeightedPath p) {
      final nodes = p.nodes
          .whereType<String>()
          .map((id) => graph.nodes[id]!)
          .toList();
      final physical = p.arcs.where((a) => a.edgeIndex >= 0).toList();
      final coordinates = <List<double>>[
        if (nodes.isNotEmpty) [nodes.first.longitude, nodes.first.latitude],
      ];
      var meters = 0.0;
      final kinds = <String>[];
      for (final arc in physical) {
        final edge = graph.edges[arc.edgeIndex];
        meters += edge.costMeters;
        coordinates.addAll(
          arc.from == edge.from ? edge.geometry : edge.geometry.reversed,
        );
        final next = graph.nodes[arc.to]!;
        coordinates.add([next.longitude, next.latitude]);
        if (kinds.isEmpty || kinds.last != edge.type) kinds.add(edge.type);
      }
      return GraphAlternative(
        GraphRoute(
          nodes,
          meters,
          coordinates: removeRepeatedPoints(coordinates),
        ),
        p.seconds,
        List.unmodifiable(physical.map((a) => a.edgeIndex)),
        List.unmodifiable(kinds),
      );
    }

    final result = yenPaths(
      arcs,
      source,
      sink,
      limit: limit,
      maxExpansions: options.maxExpansions,
      distinct: (candidate, others) {
        final path = convert(candidate);
        return !others.any((other) {
          final previous = convert(other), indexes = path.edgeIndexes.toSet();
          final shared = previous.edgeIndexes
              .toSet()
              .intersection(indexes)
              .fold(0.0, (sum, i) => sum + graph.edges[i].costMeters);
          final denominator = math.min(
            path.route.distanceMeters,
            previous.route.distanceMeters,
          );
          return (denominator > 0 &&
              shared / denominator >= options.maximumSharedFraction);
        });
      },
    );
    final output = GraphAlternativesResult(
      List.unmodifiable(result.paths.map(convert)),
      truncated: result.truncated,
    );
    if (_searchCache.length >= 32) _searchCache.remove(_searchCache.keys.first);
    _searchCache[cacheKey] = output;
    return output;
  }

  /// La confirmación indica que el usuario comprobó el acceso físico al camino.
  /// La geometría comienza en la proyección, nunca en una unión GPS inventada.
  LocationAccessRoute? routeFromLocation(
    double latitude,
    double longitude,
    String buildingId, {
    required double accuracyMeters,
    required bool segmentAccessConfirmed,
    bool accessibleOnly = false,
  }) {
    if (!accuracyMeters.isFinite ||
        accuracyMeters < 0 ||
        accuracyMeters > 20 ||
        !segmentAccessConfirmed)
      return null;
    final projection = nearestWalkableSegment(
      graph,
      latitude,
      longitude,
      maxDistanceMeters: 5,
      accessibleOnly: accessibleOnly,
    );
    if (projection == null) return null;
    LocationAccessRoute? best;
    for (final access in accesses.where(
      (a) =>
          a.buildingId == buildingId &&
          a.enabled &&
          a.canEnter &&
          (!accessibleOnly || a.accessible),
    )) {
      final route = routeFromProjection(
        graph,
        projection,
        access.nodeId,
        segmentAccessConfirmed: true,
        accessibleOnly: accessibleOnly,
        canTraverse: (from, to, edge) =>
            _canTraverse(from, to, edge, accessibleOnly: accessibleOnly),
      );
      if (route != null &&
          (best == null || route.distanceMeters < best.route.distanceMeters)) {
        best = LocationAccessRoute(route, access, projection);
      }
    }
    return best;
  }

  /// Alternativas desde un punto proyectado; no incluye unión GPS-segmento.
  ProjectedAlternatives? alternativesFromLocation(
    double latitude,
    double longitude,
    String buildingId, {
    required double accuracyMeters,
    required bool segmentAccessConfirmed,
    bool accessibleOnly = false,
    String? roomId,
    WalkingOptions options = const WalkingOptions(),
  }) {
    if (!accuracyMeters.isFinite ||
        accuracyMeters < 0 ||
        accuracyMeters > 20 ||
        !segmentAccessConfirmed)
      return null;
    final projection = nearestWalkableSegment(
      graph,
      latitude,
      longitude,
      maxDistanceMeters: 5,
      accessibleOnly: accessibleOnly,
    );
    if (projection == null) return null;
    var tempId = '__gps_projection__';
    while (graph.nodes.containsKey(tempId)) {
      tempId = '_$tempId';
    }
    var tempBuilding = '__gps_origin__';
    while (accesses.any((a) => a.buildingId == tempBuilding)) {
      tempBuilding = '_$tempBuilding';
    }
    final edge = projection.edge;
    final from = graph.nodes[edge.from]!, to = graph.nodes[edge.to]!;
    final points = <List<double>>[
      [from.longitude, from.latitude],
      ...edge.geometry,
      [to.longitude, to.latitude],
    ];
    final before = points.sublist(1, projection.segmentIndex + 1);
    final after = points.sublist(
      projection.segmentIndex + 1,
      points.length - 1,
    );
    GraphEdge part(
      String a,
      String b,
      double fraction,
      List<List<double>> shape,
    ) => GraphEdge(
      from: a,
      to: b,
      costMeters: edge.costMeters * fraction,
      penaltySeconds: edge.penaltySeconds * fraction,
      enabled: edge.enabled,
      accessible: edge.accessible,
      bidirectional: false,
      type: edge.type,
      geometry: shape,
    );
    final temporary = GraphNode(
      id: tempId,
      campusId: campusId,
      latitude: projection.latitude,
      longitude: projection.longitude,
      type: 'buildingEntrance',
      buildingId: tempBuilding,
    );
    final split = CampusGraph(
      [...graph.nodes.values, temporary],
      [
        ...graph.edges.where((candidate) => !identical(candidate, edge)),
        part(edge.from, tempId, projection.fraction, before),
        part(tempId, edge.to, 1 - projection.fraction, after),
        if (edge.bidirectional)
          part(
            edge.to,
            tempId,
            1 - projection.fraction,
            after.reversed.toList(),
          ),
        if (edge.bidirectional)
          part(
            tempId,
            edge.from,
            projection.fraction,
            before.reversed.toList(),
          ),
      ],
    );
    final tempAccess = BuildingAccess(
      id: tempId,
      campusId: campusId,
      buildingId: tempBuilding,
      name: 'Camino confirmado',
      nodeId: tempId,
      latitude: projection.latitude,
      longitude: projection.longitude,
      accessible: edge.accessible,
    );
    final augmented = CampusNavigationData(
      campusId: campusId,
      version: version,
      graph: split,
      accesses: [...accesses, tempAccess],
    );
    return ProjectedAlternatives(
      projection,
      augmented.alternativesBetweenBuildings(
        tempBuilding,
        buildingId,
        accessibleOnly: accessibleOnly,
        roomId: roomId,
        options: options,
      ),
    );
  }

  bool _canTraverse(
    GraphNode from,
    GraphNode to,
    GraphEdge edge, {
    bool accessibleOnly = false,
  }) {
    const indoorTypes = {
      'room',
      'corridor',
      'staircase',
      'stairs',
      'elevator',
      'indoor',
    };
    bool allowed(GraphNode entrance, bool entering) => accesses.any(
      (access) =>
          access.nodeId == entrance.id &&
          access.enabled &&
          (!accessibleOnly || access.accessible) &&
          (entering ? access.canEnter : access.canExit),
    );
    final fromEntrance = from.type.toLowerCase() == 'buildingentrance';
    final toEntrance = to.type.toLowerCase() == 'buildingentrance';
    if (fromEntrance &&
        !allowed(from, indoorTypes.contains(to.type.toLowerCase())))
      return false;
    if (toEntrance &&
        !allowed(to, !indoorTypes.contains(from.type.toLowerCase())))
      return false;
    return true;
  }
}

class SegmentProjection {
  const SegmentProjection(
    this.edge,
    this.longitude,
    this.latitude,
    this.distanceMeters,
    this.fraction,
    this.segmentIndex,
  );
  final GraphEdge edge;
  final double longitude, latitude, distanceMeters, fraction;
  final int segmentIndex;
}

/// Proyección geométrica únicamente: no certifica que el acceso desde GPS esté libre.
SegmentProjection? nearestWalkableSegment(
  CampusGraph graph,
  double latitude,
  double longitude, {
  required double maxDistanceMeters,
  bool accessibleOnly = false,
}) {
  if (!latitude.isFinite ||
      !longitude.isFinite ||
      latitude.abs() > 90 ||
      longitude.abs() > 180 ||
      !maxDistanceMeters.isFinite ||
      maxDistanceMeters < 0)
    return null;
  SegmentProjection? best;
  for (final edge in graph.edges) {
    if (!edge.enabled ||
        (accessibleOnly && !edge.accessible) ||
        !{
          'walkway',
          'ramp',
          'path',
          'plaza',
          'shortcut',
        }.contains(edge.type.toLowerCase()))
      continue;
    final a = graph.nodes[edge.from]!, b = graph.nodes[edge.to]!;
    const outdoorTypes = {
      'intersection',
      'walkway',
      'buildingentrance',
      'campusentrance',
      'ramp',
    };
    if (!outdoorTypes.contains(a.type.toLowerCase()) ||
        !outdoorTypes.contains(b.type.toLowerCase()))
      continue;
    final points = <List<double>>[
      [a.longitude, a.latitude],
      ...edge.geometry,
      [b.longitude, b.latitude],
    ];
    final lengths = <double>[];
    for (var i = 1; i < points.length; i++) {
      lengths.add(
        haversineMeters(
          points[i - 1][1],
          points[i - 1][0],
          points[i][1],
          points[i][0],
        ),
      );
    }
    final total = lengths.fold<double>(0, (x, y) => x + y);
    var before = 0.0;
    for (var i = 0; i < lengths.length; i++) {
      final p = points[i], q = points[i + 1];
      final scale = math.cos(latitude * math.pi / 180);
      final dx = (q[0] - p[0]) * scale, dy = q[1] - p[1];
      final denominator = dx * dx + dy * dy;
      final t = denominator == 0
          ? 0.0
          : (((longitude - p[0]) * scale * dx + (latitude - p[1]) * dy) /
                    denominator)
                .clamp(0.0, 1.0);
      final lon = p[0] + (q[0] - p[0]) * t, lat = p[1] + (q[1] - p[1]) * t;
      final distance = haversineMeters(latitude, longitude, lat, lon);
      if (distance <= maxDistanceMeters &&
          (best == null || distance < best.distanceMeters)) {
        best = SegmentProjection(
          edge,
          lon,
          lat,
          distance,
          total == 0 ? 0 : (before + lengths[i] * t) / total,
          i,
        );
      }
      before += lengths[i];
    }
  }
  return best;
}

/// Inicia en la proyección, sin dibujar ni asumir un enlace recto desde el GPS.
/// El llamador debe validar por separado el acceso del usuario al segmento.
GraphRoute? routeFromProjection(
  CampusGraph graph,
  SegmentProjection projection,
  String destination, {
  required bool segmentAccessConfirmed,
  bool accessibleOnly = false,
  bool Function(GraphNode from, GraphNode to, GraphEdge edge)? canTraverse,
}) {
  final edge = projection.edge;
  if (!segmentAccessConfirmed ||
      !graph.edges.contains(edge) ||
      !edge.enabled ||
      (accessibleOnly && !edge.accessible))
    return null;
  final from = graph.nodes[edge.from]!, to = graph.nodes[edge.to]!;
  final points = <List<double>>[
    [from.longitude, from.latitude],
    ...edge.geometry,
    [to.longitude, to.latitude],
  ];
  if (projection.segmentIndex < 0 ||
      projection.segmentIndex >= points.length - 1 ||
      projection.fraction < 0 ||
      projection.fraction > 1)
    return null;
  final projected = [projection.longitude, projection.latitude];
  GraphRoute? best;
  void consider(
    String endpoint,
    double segmentCost,
    List<List<double>> prefix,
  ) {
    final tail = graph.shortestPath(
      endpoint,
      destination,
      accessibleOnly: accessibleOnly,
      canTraverse: canTraverse,
    );
    if (tail == null) return;
    final total = segmentCost + tail.distanceMeters;
    if (best == null || total < best!.distanceMeters) {
      best = GraphRoute(
        tail.nodes,
        total,
        coordinates: removeRepeatedPoints([
          projected,
          ...prefix,
          ...tail.coordinates.skip(1),
        ]),
      );
    }
  }

  if (canTraverse == null || canTraverse(from, to, edge))
    consider(
      edge.to,
      edge.costMeters * (1 - projection.fraction),
      points.sublist(projection.segmentIndex + 1),
    );
  if (edge.bidirectional &&
      (canTraverse == null || canTraverse(to, from, edge))) {
    consider(
      edge.from,
      edge.costMeters * projection.fraction,
      points.sublist(0, projection.segmentIndex + 1).reversed.toList(),
    );
  }
  return best;
}
