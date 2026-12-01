import 'dart:math' as math;

/// Coordenadas WGS84; el grafo solo debe cargarse con conexiones verificadas.
class GraphNode {
  const GraphNode({
    required this.id,
    required this.campusId,
    required this.latitude,
    required this.longitude,
    required this.type,
    this.name,
    this.buildingId,
    this.roomId,
    this.floor,
    this.accessible,
  });
  final String id, campusId, type;
  final double latitude, longitude;
  final String? name, buildingId, roomId;
  final int? floor;
  final bool? accessible;
}

class GraphEdge {
  const GraphEdge({
    required this.from,
    required this.to,
    required this.costMeters,
    this.id,
    this.description,
    this.bidirectional = true,
    this.accessible = false,
    this.enabled = true,
    this.type = 'walkway',
    this.geometry = const [],
    this.penaltySeconds = 0,
  });
  final String from, to;
  final String? id, description;
  final double costMeters;
  final bool bidirectional, accessible;
  final bool enabled;
  final String type;
  final double penaltySeconds;

  /// Puntos intermedios en orden GeoJSON [longitud, latitud].
  final List<List<double>> geometry;
}

class GraphRoute {
  const GraphRoute(
    this.nodes,
    this.distanceMeters, {
    this.coordinates = const [],
  });
  final List<GraphNode> nodes;
  final double distanceMeters;
  final List<List<double>> coordinates;
}

/// Dijkstra admite costos interiores explícitos sin asumir una heurística GPS.
class CampusGraph {
  CampusGraph(Iterable<GraphNode> nodes, Iterable<GraphEdge> edges)
    : nodes = Map.unmodifiable({for (final n in nodes) n.id: n}),
      edges = List.unmodifiable(edges) {
    final list = nodes.toList();
    if (list.length != this.nodes.length ||
        list.any(
          (n) =>
              n.id.isEmpty ||
              n.campusId.isEmpty ||
              !n.latitude.isFinite ||
              !n.longitude.isFinite ||
              n.latitude.abs() > 90 ||
              n.longitude.abs() > 180,
        )) {
      throw ArgumentError('Nodos inválidos o duplicados');
    }
    for (final edge in this.edges) {
      final from = this.nodes[edge.from], to = this.nodes[edge.to];
      if (from == null ||
          to == null ||
          from.campusId != to.campusId ||
          edge.from == edge.to ||
          edge.type.isEmpty ||
          edge.geometry.any(
            (p) =>
                p.length != 2 ||
                !p[0].isFinite ||
                !p[1].isFinite ||
                p[0].abs() > 180 ||
                p[1].abs() > 90,
          ) ||
          !edge.costMeters.isFinite ||
          !edge.penaltySeconds.isFinite ||
          edge.penaltySeconds < 0 ||
          edge.costMeters < 0) {
        throw ArgumentError('Conexión inválida');
      }
    }
  }
  final Map<String, GraphNode> nodes;
  final List<GraphEdge> edges;

  /// El proveedor de datos debe confirmar que las conexiones son transitables.
  factory CampusGraph.fromJson(Map<String, dynamic> json) {
    final rawNodes = json['nodes'] as List<dynamic>;
    final rawEdges = json['edges'] as List<dynamic>;
    return CampusGraph(
      rawNodes.map((raw) {
        final n = raw as Map<String, dynamic>;
        return GraphNode(
          id: n['id'] as String,
          campusId: n['campusId'] as String,
          latitude: (n['latitude'] as num).toDouble(),
          longitude: (n['longitude'] as num).toDouble(),
          type: n['type'] as String,
          name: n['name'] as String?,
          buildingId: n['buildingId'] as String?,
          roomId: n['roomId'] as String?,
          floor: (n['floor'] as num?)?.toInt(),
          accessible: n['accessible'] as bool?,
        );
      }).toList(),
      rawEdges.map((raw) {
        final e = raw as Map<String, dynamic>;
        const supported = {
          'id',
          'description',
          'from',
          'to',
          'costMeters',
          'bidirectional',
          'accessible',
          'enabled',
          'type',
          'geometry',
          'penaltySeconds',
        };
        if (e.keys.any((key) => !supported.contains(key))) {
          throw const FormatException(
            'Una conexión contiene propiedades no admitidas; revisa sus restricciones antes de importarla.',
          );
        }
        return GraphEdge(
          id: e['id'] as String?,
          description: e['description'] as String?,
          from: e['from'] as String,
          to: e['to'] as String,
          costMeters: (e['costMeters'] as num).toDouble(),
          bidirectional: e['bidirectional'] as bool? ?? true,
          accessible: e['accessible'] as bool? ?? false,
          enabled: e['enabled'] as bool? ?? true,
          type: e['type'] as String? ?? 'walkway',
          penaltySeconds: (e['penaltySeconds'] as num?)?.toDouble() ?? 0,
          geometry: (e['geometry'] as List<dynamic>? ?? [])
              .map(
                (p) => (p as List<dynamic>)
                    .map((v) => (v as num).toDouble())
                    .toList(),
              )
              .toList(),
        );
      }).toList(),
    );
  }

  GraphRoute? shortestPath(
    String origin,
    String destination, {
    bool accessibleOnly = false,
    bool Function(GraphNode from, GraphNode to, GraphEdge edge)? canTraverse,
  }) {
    if (!nodes.containsKey(origin) || !nodes.containsKey(destination))
      return null;
    if (accessibleOnly &&
        (nodes[origin]!.accessible == false ||
            nodes[destination]!.accessible == false)) {
      return null;
    }
    final distances = <String, double>{origin: 0};
    final previous = <String, String>{};
    final previousEdge = <String, GraphEdge>{};
    final visited = <String>{};
    while (true) {
      String? current;
      var best = double.infinity;
      for (final entry in distances.entries) {
        if (!visited.contains(entry.key) && entry.value < best) {
          current = entry.key;
          best = entry.value;
        }
      }
      if (current == null) return null;
      if (current == destination) {
        final result = <GraphNode>[];
        String? id = current;
        while (id != null) {
          result.add(nodes[id]!);
          id = previous[id];
        }
        final ordered = result.reversed.toList();
        final coordinates = <List<double>>[];
        if (ordered.isNotEmpty)
          coordinates.add([ordered.first.longitude, ordered.first.latitude]);
        for (var i = 1; i < ordered.length; i++) {
          final edge = previousEdge[ordered[i].id]!;
          coordinates.addAll(
            edge.from == ordered[i - 1].id
                ? edge.geometry
                : edge.geometry.reversed,
          );
          coordinates.add([ordered[i].longitude, ordered[i].latitude]);
        }
        return GraphRoute(
          ordered,
          best,
          coordinates: removeRepeatedPoints(coordinates),
        );
      }
      visited.add(current);
      for (final edge in edges) {
        if (!edge.enabled) continue;
        if (accessibleOnly && !edge.accessible) continue;
        final next = edge.from == current
            ? edge.to
            : edge.bidirectional && edge.to == current
            ? edge.from
            : null;
        if (next == null || visited.contains(next)) continue;
        if (accessibleOnly &&
            (nodes[current]!.accessible == false ||
                nodes[next]!.accessible == false))
          continue;
        if (canTraverse != null &&
            !canTraverse(nodes[current]!, nodes[next]!, edge))
          continue;
        final candidate = best + edge.costMeters;
        if (candidate < (distances[next] ?? double.infinity)) {
          distances[next] = candidate;
          previous[next] = current;
          previousEdge[next] = edge;
        }
      }
    }
  }

  /// Devuelve un nodo transitable cercano, sin crear una conexión ficticia.
  GraphNode? nearestNode(
    double latitude,
    double longitude,
    String campusId, {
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
    GraphNode? result;
    var best = maxDistanceMeters;
    for (final node in outdoorNodes(campusId, accessibleOnly: accessibleOnly)) {
      final distance = haversineMeters(
        latitude,
        longitude,
        node.latitude,
        node.longitude,
      );
      if (distance <= best) {
        best = distance;
        result = node;
      }
    }
    return result;
  }

  Iterable<GraphNode> outdoorNodes(
    String campusId, {
    bool accessibleOnly = false,
  }) {
    const types = {
      'intersection',
      'walkway',
      'buildingentrance',
      'campusentrance',
    };
    final eligible = {
      for (final edge in edges)
        if (edge.enabled && (!accessibleOnly || edge.accessible)) ...[
          edge.from,
          edge.to,
        ],
    };
    return nodes.values.where(
      (node) =>
          node.campusId == campusId &&
          eligible.contains(node.id) &&
          types.contains(node.type.toLowerCase()),
    );
  }
}

/// Elimina solo duplicados consecutivos exactos; no altera el trazado verificado.
List<List<double>> removeRepeatedPoints(Iterable<List<double>> coordinates) {
  final result = <List<double>>[];
  for (final point in coordinates) {
    if (result.isEmpty ||
        result.last[0] != point[0] ||
        result.last[1] != point[1]) {
      result.add(List<double>.unmodifiable(point));
    }
  }
  return List.unmodifiable(result);
}

/// Longitud geográfica de una arista, incluido su trazado intermedio.
double edgeGeometryLengthMeters(CampusGraph graph, GraphEdge edge) {
  final from = graph.nodes[edge.from]!, to = graph.nodes[edge.to]!;
  final points = [
    [from.longitude, from.latitude],
    ...edge.geometry,
    [to.longitude, to.latitude],
  ];
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += haversineMeters(
      points[i - 1][1],
      points[i - 1][0],
      points[i][1],
      points[i][0],
    );
  }
  return length;
}

/// Distancia aproximada al segmento de la ruta más cercano, en metros.
double distanceToPolylineMeters(
  double latitude,
  double longitude,
  List<List<double>> line,
) {
  if (!latitude.isFinite ||
      !longitude.isFinite ||
      latitude.abs() > 90 ||
      longitude.abs() > 180 ||
      line.length < 2)
    return double.infinity;
  var best = double.infinity;
  final scale = math.cos(latitude * math.pi / 180);
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1], b = line[i];
    if (a.length < 2 || b.length < 2) continue;
    final dx = (b[0] - a[0]) * scale, dy = b[1] - a[1];
    final denominator = dx * dx + dy * dy;
    final t = denominator == 0
        ? 0.0
        : (((longitude - a[0]) * scale * dx + (latitude - a[1]) * dy) /
                  denominator)
              .clamp(0.0, 1.0);
    final x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t;
    final distance = haversineMeters(latitude, longitude, y, x);
    if (distance < best) best = distance;
  }
  return best;
}

double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const radians = math.pi / 180;
  final dLat = (lat2 - lat1) * radians, dLon = (lon2 - lon1) * radians;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * radians) *
          math.cos(lat2 * radians) *
          math.pow(math.sin(dLon / 2), 2);
  return 12742000 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
}

bool equivalentPolylines(
  List<List<double>> a,
  List<List<double>> b, {
  double toleranceMeters = 1,
}) {
  if (a.length < 2 || b.length < 2) return false;
  double length(List<List<double>> line) {
    var total = 0.0;
    for (var i = 1; i < line.length; i++) {
      total += haversineMeters(
        line[i - 1][1],
        line[i - 1][0],
        line[i][1],
        line[i][0],
      );
    }
    return total;
  }

  if ((length(a) - length(b)).abs() >
      math.max(toleranceMeters, math.min(length(a), length(b)) * .01))
    return false;
  bool near(List<List<double>> line, List<List<double>> other) {
    for (var i = 1; i < line.length; i++) {
      final start = line[i - 1], end = line[i];
      final steps = math.max(
        1,
        (haversineMeters(start[1], start[0], end[1], end[0]) / 1).ceil(),
      );
      for (var j = 0; j <= steps; j++) {
        final t = j / steps;
        if (distanceToPolylineMeters(
              start[1] + (end[1] - start[1]) * t,
              start[0] + (end[0] - start[0]) * t,
              other,
            ) >
            toleranceMeters)
          return false;
      }
    }
    return true;
  }

  return near(a, b) && near(b, a);
}

List<List<double>> edgeCoordinates(CampusGraph graph, GraphEdge edge) => [
  [graph.nodes[edge.from]!.longitude, graph.nodes[edge.from]!.latitude],
  ...edge.geometry,
  [graph.nodes[edge.to]!.longitude, graph.nodes[edge.to]!.latitude],
];

/// Duplicado solo si comparte trazado y sentido transitable.
bool duplicatePhysicalDirection(CampusGraph graph, GraphEdge a, GraphEdge b) {
  final same = a.from == b.from && a.to == b.to;
  final reverse = a.from == b.to && a.to == b.from;
  return (same || (reverse && (a.bidirectional || b.bidirectional))) &&
      equivalentPolylines(edgeCoordinates(graph, a), edgeCoordinates(graph, b));
}
