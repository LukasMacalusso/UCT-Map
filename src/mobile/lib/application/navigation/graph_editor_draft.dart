export 'campus_geometry.dart';
import 'campus_geometry.dart';

import 'dart:convert';
import 'dart:math' as math;

import '../../domain/entities/room.dart';
import '../../domain/entities/building.dart';
import 'campus_graph.dart';
import 'campus_navigation.dart';

const editorNodeTypes = <String, String>{
  'buildingReference': 'Referencia de edificio (no transitable)',
  'walkway': 'Camino peatonal',
  'intersection': 'Intersección',
  'campusEntrance': 'Entrada al campus',
  'buildingEntrance': 'Acceso de edificio',
  'corridor': 'Pasillo',
  'room': 'Sala',
  'staircase': 'Escalera',
  'elevator': 'Ascensor',
  'ramp': 'Rampa',
  'indoor': 'Interior',
};
const editorEdgeTypes = <String, String>{
  'walkway': 'Camino peatonal',
  'path': 'Sendero',
  'shortcut': 'Atajo verificado',
  'plaza': 'Patio o explanada',
  'corridor': 'Pasillo',
  'indoor': 'Interior',
  'stairs': 'Escaleras',
  'staircase': 'Escalera',
  'elevator': 'Ascensor',
  'ramp': 'Rampa',
};

class GraphValidation {
  GraphValidation(this.errors, this.warnings);
  final List<String> errors, warnings;
  bool get canActivate => errors.isEmpty;
}

/// Estado reversible del editor. El JSON usa los modelos del motor existente.
/// La edición no cambia nunca la copia activa del repositorio.
class GraphEditorDraft {
  GraphEditorDraft.empty(String campusId)
    : _data = {
        'formatVersion': 1,
        'campusId': campusId,
        'version': 1,
        'nodes': <dynamic>[],
        'edges': <dynamic>[],
        'accesses': <dynamic>[],
      } {
    markSaved();
  }

  GraphEditorDraft.fromSource(String source) : _data = _parse(source) {
    markSaved();
  }
  Map<String, dynamic> _data;
  final _undo = <String>[], _redo = <String>[];
  String _saved = '';
  int _sequence = 0;
  String get campusId => _data['campusId'] as String;
  List<Map<String, dynamic>> get nodes => List.unmodifiable(
    (_data['nodes'] as List).map(
      (n) => Map<String, dynamic>.unmodifiable(n as Map<String, dynamic>),
    ),
  );
  List<Map<String, dynamic>> get edges => List.unmodifiable(
    (_data['edges'] as List).map(
      (e) => Map<String, dynamic>.unmodifiable(e as Map<String, dynamic>),
    ),
  );
  List<Map<String, dynamic>> get accesses => List.unmodifiable(
    (_data['accesses'] as List).map(
      (a) => Map<String, dynamic>.unmodifiable(a as Map<String, dynamic>),
    ),
  );
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get dirty => encode() != _saved;
  String encode() => const JsonEncoder.withIndent('  ').convert(_data);
  CampusNavigationData get navigation => CampusNavigationData.decode(encode());
  void markSaved() => _saved = encode();
  String _id(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  static Map<String, dynamic> _parse(String source) {
    if (utf8.encode(source).length > 5 * 1024 * 1024)
      throw const FormatException('El grafo supera 5 MB');
    try {
      final raw = jsonDecode(source);
      if (raw is! Map<String, dynamic> || (raw['formatVersion'] ?? 1) != 1) {
        throw const FormatException('Formato de grafo no compatible');
      }
      const keys = {
        'formatVersion',
        'campusId',
        'version',
        'nodes',
        'edges',
        'accesses',
        'activatedAt',
        'verifiedByUser',
      };
      if (raw.keys.any((k) => !keys.contains(k)))
        throw const FormatException(
          'El archivo contiene restricciones o campos no admitidos',
        );
      for (final key in ['nodes', 'edges', 'accesses']) {
        if (raw[key] is! List) throw FormatException('Falta la lista $key');
      }
      final edgeIds = <String>{};
      var i = 0;
      for (final value in raw['edges'] as List) {
        final e = value as Map<String, dynamic>;
        e['id'] ??= 'legacy-edge-${i++}';
        if (e['id'] is! String ||
            (e['id'] as String).isEmpty ||
            !edgeIds.add(e['id'] as String)) {
          throw const FormatException(
            'Identificadores de aristas vacíos o duplicados',
          );
        }
      }
      for (final value in raw['nodes'] as List) {
        final n = value as Map<String, dynamic>;
        const nodeKeys = {
          'id',
          'campusId',
          'latitude',
          'longitude',
          'type',
          'name',
          'buildingId',
          'roomId',
          'floor',
          'accessible',
        };
        if (n.keys.any((k) => !nodeKeys.contains(k)))
          throw const FormatException('Nodo con campos no admitidos');
        if (n['floor'] != null && n['floor'] is! int)
          throw const FormatException('El piso debe ser entero');
      }
      for (final n in raw['nodes'] as List) {
        if (!editorNodeTypes.containsKey(n['type']))
          throw const FormatException('Tipo de nodo no admitido');
      }
      for (final e in raw['edges'] as List) {
        if (!editorEdgeTypes.containsKey(e['type'] ?? 'walkway'))
          throw const FormatException('Tipo de camino no admitido');
      }
      for (final a in raw['accesses'] as List) {
        if (!{
          'main',
          'secondary',
          'accessible',
        }.contains(a['kind'] ?? 'secondary'))
          throw const FormatException('Tipo de acceso no admitido');
      }
      raw['formatVersion'] = 1;
      raw.remove('activatedAt');
      raw.remove('verifiedByUser');
      CampusNavigationData.decode(jsonEncode(raw));
      return raw;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'JSON inválido: revisa nodos, aristas, accesos e identificadores',
      );
    }
  }

  void _commit(void Function(Map<String, dynamic>) change) {
    final before = encode();
    final copy = jsonDecode(before) as Map<String, dynamic>;
    change(copy);
    // Mantener consistencia estructural; los pendientes geográficos se validan aparte.
    final normalized = _parse(jsonEncode(copy));
    _undo.add(before);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    _data = normalized;
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(encode());
    _data = _parse(_undo.removeLast());
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(encode());
    _data = _parse(_redo.removeLast());
  }

  void importSource(String source) {
    final incoming = _parse(source);
    if (incoming['campusId'] != campusId)
      throw const FormatException('El archivo pertenece a otro campus');
    _commit((copy) {
      copy.clear();
      copy.addAll(incoming);
    });
  }

  String addNode(double latitude, double longitude) {
    final id = _id('node');
    _commit(
      (d) => (d['nodes'] as List).add({
        'id': id,
        'campusId': campusId,
        'latitude': latitude,
        'longitude': longitude,
        'type': 'walkway',
      }),
    );
    return id;
  }

  String addBuildingReference(Building building) {
    if (building.campusId != campusId)
      throw const FormatException('Edificio de otro campus');
    if (nodes.any(
      (n) => n['type'] == 'buildingReference' && n['buildingId'] == building.id,
    )) {
      throw const FormatException('Este edificio ya tiene una referencia');
    }
    final id = _id('building');
    _commit(
      (d) => (d['nodes'] as List).add({
        'id': id,
        'campusId': campusId,
        'latitude': building.latitude,
        'longitude': building.longitude,
        'type': 'buildingReference',
        'name': building.name,
        'buildingId': building.id,
      }),
    );
    return id;
  }

  void moveNode(String id, double latitude, double longitude) => _commit((d) {
    final n = (d['nodes'] as List).cast<Map<String, dynamic>>().firstWhere(
      (n) => n['id'] == id,
    );
    if (n['type'] == 'buildingReference')
      throw const FormatException(
        'La referencia conserva las coordenadas de Campus. Mueve un acceso real.',
      );
    n['latitude'] = latitude;
    n['longitude'] = longitude;
    for (final a in (d['accesses'] as List).cast<Map<String, dynamic>>().where(
      (a) => a['nodeId'] == id,
    )) {
      a['latitude'] = latitude;
      a['longitude'] = longitude;
    }
    for (final e in (d['edges'] as List).cast<Map<String, dynamic>>().where(
      (e) => e['from'] == id || e['to'] == id,
    )) {
      _measure(d, e);
    }
  });
  void deleteNode(String id) => _commit((d) {
    (d['nodes'] as List).removeWhere((n) => n['id'] == id);
    (d['edges'] as List).removeWhere((e) => e['from'] == id || e['to'] == id);
    (d['accesses'] as List).removeWhere((a) => a['nodeId'] == id);
  });
  void updateNode(
    String id,
    Map<String, dynamic> properties, {
    Map<String, dynamic>? access,
  }) => _commit((d) {
    final n = (d['nodes'] as List).cast<Map<String, dynamic>>().firstWhere(
      (n) => n['id'] == id,
    );
    for (final key in [
      'name',
      'type',
      'buildingId',
      'roomId',
      'floor',
      'accessible',
    ]) {
      if (properties[key] == null) {
        n.remove(key);
      } else {
        n[key] = properties[key];
      }
    }
    (d['accesses'] as List).removeWhere((a) => a['nodeId'] == id);
    if (n['type'] == 'buildingEntrance' && access != null) {
      (d['accesses'] as List).add({
        ...access,
        'id': 'access-$id',
        'nodeId': id,
        'campusId': campusId,
        'buildingId': n['buildingId'],
        'latitude': n['latitude'],
        'longitude': n['longitude'],
        if (n['floor'] != null) 'floor': n['floor'],
      });
    }
  });
  String connect(
    String from,
    String to, {
    List<List<double>> geometry = const [],
  }) {
    if (from == to)
      throw const FormatException('Selecciona dos nodos distintos');
    final graph = navigation.graph;
    if ([from, to].any((id) => graph.nodes[id]?.type == 'buildingReference')) {
      throw const FormatException(
        'Conecta entradas reales; el centro solo representa al edificio.',
      );
    }
    final candidate = GraphEdge(
      from: from,
      to: to,
      costMeters: 0,
      geometry: geometry,
    );
    if (graph.edges.any(
      (e) => duplicatePhysicalDirection(graph, e, candidate),
    )) {
      throw const FormatException(
        'Ya existe ese trazado. Para otro camino, añade puntos intermedios al conectar.',
      );
    }
    final id = _id('edge');
    _commit((d) {
      final e = <String, dynamic>{
        'id': id,
        'from': from,
        'to': to,
        'type': 'walkway',
        'bidirectional': true,
        'accessible': false,
        'enabled': true,
        'geometry': geometry,
        'costMeters': 0,
      };
      _measure(d, e);
      (d['edges'] as List).add(e);
    });
    return id;
  }

  void deleteEdge(String id) =>
      _commit((d) => (d['edges'] as List).removeWhere((e) => e['id'] == id));
  void updateEdge(String id, Map<String, dynamic> properties) => _commit((d) {
    final e = (d['edges'] as List).cast<Map<String, dynamic>>().firstWhere(
      (e) => e['id'] == id,
    );
    for (final k in [
      'type',
      'bidirectional',
      'accessible',
      'enabled',
      'description',
    ]) {
      if (properties.containsKey(k)) e[k] = properties[k];
    }
    _measure(d, e);
  });
  String splitEdge(String id, double latitude, double longitude) {
    final current = navigation;
    final index = edges.indexWhere((e) => e['id'] == id);
    if (index < 0) throw const FormatException('Arista inexistente');
    final edge = current.graph.edges[index];
    final projected = nearestWalkableSegment(
      CampusGraph(current.graph.nodes.values, [edge]),
      latitude,
      longitude,
      maxDistanceMeters: 20,
    );
    if (projected == null ||
        projected.fraction < .001 ||
        projected.fraction > .999) {
      throw const FormatException(
        'Selecciona el interior de un camino exterior habilitado (a menos de 20 m)',
      );
    }
    final nodeId = _id('node');
    _commit((d) {
      final source = (d['edges'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((e) => e['id'] == id);
      final mid = (source['geometry'] as List? ?? [])
          .map((p) => (p as List).map((v) => (v as num).toDouble()).toList())
          .toList();
      (d['nodes'] as List).add({
        'id': nodeId,
        'campusId': campusId,
        'type': 'intersection',
        'latitude': projected.latitude,
        'longitude': projected.longitude,
      });
      final first = <String, dynamic>{
        ...source,
        'id': _id('edge'),
        'to': nodeId,
        'geometry': mid.take(projected.segmentIndex).toList(),
      };
      final second = <String, dynamic>{
        ...source,
        'id': _id('edge'),
        'from': nodeId,
        'geometry': mid.skip(projected.segmentIndex).toList(),
      };
      _measure(d, first);
      _measure(d, second);
      (d['edges'] as List).removeWhere((e) => e['id'] == id);
      (d['edges'] as List).addAll([first, second]);
    });
    return nodeId;
  }

  static void _measure(Map<String, dynamic> d, Map<String, dynamic> e) {
    final from = (d['nodes'] as List).firstWhere((n) => n['id'] == e['from']);
    final to = (d['nodes'] as List).firstWhere((n) => n['id'] == e['to']);
    final ps = <List<num>>[
      [from['longitude'], from['latitude']],
      for (final p in (e['geometry'] as List? ?? [])) (p as List).cast<num>(),
      [to['longitude'], to['latitude']],
    ];
    var distance = 0.0;
    for (var i = 1; i < ps.length; i++) {
      distance += haversineMeters(
        ps[i - 1][1].toDouble(),
        ps[i - 1][0].toDouble(),
        ps[i][1].toDouble(),
        ps[i][0].toDouble(),
      );
    }
    e['costMeters'] = distance;
  }

  GraphValidation validate({
    required Set<String> buildingIds,
    required Map<String, Room> rooms,
    required List<List<double>> boundary,
    List<List<List<double>>> water = const [],
  }) {
    final errors = <String>[], warnings = <String>[];
    CampusNavigationData data;
    try {
      data = navigation;
    } catch (e) {
      return GraphValidation(['Estructura inválida: $e'], []);
    }
    if (boundary.isEmpty)
      errors.add(
        'No hay perímetro verificado de este campus; solo se permite guardar borradores.',
      );
    if (nodes.length < 2 || edges.isEmpty)
      errors.add('Se necesitan al menos dos nodos y una arista.');
    if (!data.graph.edges.any((e) => e.enabled))
      errors.add('No hay caminos habilitados.');
    final checked = <GraphEdge>[];
    final adjacency = {
      for (final n in nodes)
        if (n['type'] != 'buildingReference') n['id'] as String: <String>{},
    };
    final references = <String>{};
    for (final n in data.graph.nodes.values) {
      if (!editorNodeTypes.containsKey(n.type))
        errors.add('Tipo de nodo no admitido: ${n.id}');
      if (n.type == 'buildingReference') {
        if (n.buildingId == null ||
            !buildingIds.contains(n.buildingId) ||
            !references.add(n.buildingId!))
          errors.add('Referencia sin edificio válido o duplicada: ${n.id}');
        continue;
      }
      if (boundary.isNotEmpty &&
          !pointInPolygon([n.longitude, n.latitude], boundary))
        errors.add('Nodo fuera del campus: ${n.name ?? n.id}');
      if (water.any((ring) => pointInPolygon([n.longitude, n.latitude], ring)))
        errors.add('Nodo dentro del agua cartografiada: ${n.id}');
      if (n.buildingId != null && !buildingIds.contains(n.buildingId))
        errors.add('Edificio desconocido en ${n.id}');
      if (n.type == 'buildingEntrance' &&
          !data.accesses.any((a) => a.nodeId == n.id))
        errors.add('Acceso sin configuración: ${n.id}');
      if (n.type == 'room' && n.roomId == null)
        errors.add('Sala sin ID real: ${n.id}');
      if (n.roomId != null) {
        final room = rooms[n.roomId];
        if (room == null ||
            room.buildingId != n.buildingId ||
            room.floor != n.floor)
          errors.add(
            'La sala, edificio o piso no coincide con Campus: ${n.id}',
          );
      }
    }
    for (final e in data.graph.edges) {
      if (!editorEdgeTypes.containsKey(e.type))
        errors.add('Tipo de arista no admitido: ${e.id}');
      if (checked.any(
        (other) => duplicatePhysicalDirection(data.graph, e, other),
      )) {
        errors.add('Trazado y sentido de arista duplicados: ${e.id}');
      }
      checked.add(e);
      final length = edgeGeometryLengthMeters(data.graph, e);
      if ((length - e.costMeters).abs() > math.max(.5, length * .01))
        errors.add('Distancia desactualizada: ${e.id}');
      if (length < .01 && !{'elevator', 'stairs', 'staircase'}.contains(e.type))
        errors.add('Tramo sin longitud: ${e.id}');
      if (e.enabled) {
        adjacency[e.from]!.add(e.to);
        adjacency[e.to]!.add(e.from);
      }
      final a = data.graph.nodes[e.from]!, b = data.graph.nodes[e.to]!;
      if (a.floor != null &&
          b.floor != null &&
          a.floor != b.floor &&
          !{'stairs', 'staircase', 'elevator', 'ramp'}.contains(e.type)) {
        errors.add('Cambio de piso sin escalera, ascensor o rampa: ${e.id}');
      }

      final points = [
        [a.longitude, a.latitude],
        ...e.geometry,
        [b.longitude, b.latitude],
      ];
      for (var i = 1; i < points.length; i++) {
        if (boundary.isNotEmpty &&
            !segmentInsidePolygon(points[i - 1], points[i], boundary))
          errors.add('Tramo fuera del campus: ${e.id}');
        if (water.any(
          (ring) => segmentCrossesPolygon(points[i - 1], points[i], ring),
        ))
          errors.add('El tramo atraviesa agua cartografiada: ${e.id}');
      }
    }
    final remaining = adjacency.keys.toSet();
    var components = 0;
    while (remaining.isNotEmpty) {
      components++;
      final queue = [remaining.first];
      remaining.remove(queue.first);
      while (queue.isNotEmpty) {
        final id = queue.removeLast();
        for (final other in adjacency[id]!) {
          if (remaining.remove(other)) queue.add(other);
        }
      }
    }
    final isolated = adjacency.entries.where((e) => e.value.isEmpty).length;
    if (isolated > 0)
      warnings.add(
        '$isolated nodos aislados o conectados solo a tramos inactivos.',
      );
    if (components > 1)
      warnings.add(
        '$components componentes desconectados: algunas rutas no existirán.',
      );
    if (!data.accesses.any((a) => a.enabled && (a.canEnter || a.canExit)))
      errors.add('Falta al menos un acceso de edificio habilitado.');
    final without = buildingIds
        .where(
          (id) => !data.accesses.any((a) => a.buildingId == id && a.enabled),
        )
        .length;
    if (without > 0)
      warnings.add(
        '$without edificios sin accesos: no tendrán navegación en esta red parcial.',
      );
    if (data.graph.edges.any((e) => e.enabled && !e.accessible))
      warnings.add('Hay caminos sin accesibilidad confirmada.');
    return GraphValidation(errors.toSet().toList(), warnings.toSet().toList());
  }
}
