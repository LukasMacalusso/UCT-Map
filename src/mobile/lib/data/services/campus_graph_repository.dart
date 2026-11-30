import 'dart:convert';

import 'local_navigation_graph_store.dart';

import 'package:flutter/services.dart';

import '../../application/navigation/campus_navigation.dart';
import '../../application/navigation/campus_graph.dart';

/// Prioriza la copia local activada; después consulta el registro oficial de assets.
class CampusGraphRepository {
  const CampusGraphRepository({this.bundle, this.localStore})
    : _includeLocal = true;

  /// Revisión de archivos distribuidos, independiente del almacenamiento del dispositivo.
  const CampusGraphRepository.assetsOnly({this.bundle})
    : localStore = null,
      _includeLocal = false;
  final bool _includeLocal;
  final AssetBundle? bundle;
  final NavigationGraphStore? localStore;

  Future<CampusNavigationData?> load(String campusId) async {
    final local = _includeLocal
        ? await (localStore ?? const LocalNavigationGraphStore()).readActive(
            campusId,
          )
        : null;
    if (local != null) return _validate(local, campusId);
    final assets = bundle ?? rootBundle;
    final registry = jsonDecode(
      await assets.loadString('assets/navigation/campuses/registry.json'),
    ) as Map<String, dynamic>;
    final file = (registry['campuses'] as Map<String, dynamic>)[campusId];
    if (file == null) return null;
    if (file is! String || !RegExp(r'^[a-zA-Z0-9_-]+\.json$').hasMatch(file)) {
      throw const FormatException('Archivo de grafo inválido');
    }
    final graph = CampusNavigationData.decode(
      await assets.loadString('assets/navigation/campuses/$file'),
    );
    return _validate(graph, campusId);
  }

  CampusNavigationData _validate(CampusNavigationData graph, String campusId) {
    if (graph.campusId != campusId)
      throw const FormatException('Campus no coincide');
    for (final edge in graph.graph.edges) {
      if (!edge.enabled) continue;
      final length = edgeGeometryLengthMeters(graph.graph, edge);
      if (edge.costMeters + 1 < length * 0.98) {
        throw const FormatException(
          'La distancia de una conexión es menor que su geometría',
        );
      }
    }
    return graph;
  }
}
