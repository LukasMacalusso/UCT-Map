import '../../application/navigation/campus_graph.dart';
import '../../application/navigation/campus_navigation.dart';
import 'walking_directions.dart';

class CampusArrivalRoute {
  const CampusArrivalRoute(
    this.exterior,
    this.interior,
    this.entranceName,
    this.route,
  );
  final WalkingRoute exterior;
  final NodeRouteAlternative interior;
  final String entranceName;
  final WalkingRoute route;
  GraphNode get entrance => interior.originNode;
}

class CampusArrivalPlan {
  const CampusArrivalPlan(this.routes, this.notices, {this.truncated = false});
  final List<CampusArrivalRoute> routes;
  final List<String> notices;
  final bool truncated;
}

/// Orquesta dos proveedores de geometría; no crea caminos ni modifica el grafo.
class CampusArrivalPlanner {
  const CampusArrivalPlanner(this.exteriorRouter);
  final ExteriorWalkingRouter exteriorRouter;
  static const joinToleranceMeters = 1.0;

  Future<CampusArrivalPlan> plan(
    CampusNavigationData data,
    double latitude,
    double longitude,
    String buildingId, {
    required double accuracyMeters,
    String? roomId,
    bool accessibleOnly = false,
  }) async {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        !accuracyMeters.isFinite ||
        accuracyMeters < 0 ||
        accuracyMeters > 20) {
      throw const DirectionsException(
        'Tu ubicación es demasiado imprecisa. Espera una mejor señal GPS y vuelve a intentarlo.',
      );
    }
    final entrances =
        data.graph.nodes.values
            .where((n) => n.type.toLowerCase() == 'campusentrance')
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (entrances.isEmpty)
      throw const DirectionsException(
        'La red no tiene entradas de campus configuradas para llegar desde fuera.',
      );
    final candidates =
        <({GraphNode entrance, NodeAlternativesResult result, String name})>[];
    final notices = <String>[];
    for (var i = 0; i < entrances.length; i++) {
      final entrance = entrances[i];
      final name = entrance.name?.trim().isNotEmpty == true
          ? entrance.name!.trim()
          : 'Entrada ${i + 1}';
      final result = data.alternativesFromCampusEntrance(
        entrance.id,
        buildingId,
        roomId: roomId,
        accessibleOnly: accessibleOnly,
      );
      if (result.routes.isEmpty) {
        notices.add(
          '$name: no tiene una conexión interna válida con el destino.',
        );
      } else {
        candidates.add((entrance: entrance, result: result, name: name));
      }
    }
    if (candidates.isEmpty)
      throw const DirectionsException(
        'Ninguna entrada del campus tiene una ruta interna completa al destino. Revisa accesos, sentidos y caminos habilitados.',
      );
    final routes = <CampusArrivalRoute>[];
    // Limitar concurrencia sin descartar entradas por proximidad euclidiana.
    for (var batch = 0; batch < candidates.length; batch += 3) {
      final end = (batch + 3 < candidates.length)
          ? batch + 3
          : candidates.length;
      final results = await Future.wait(
        candidates.sublist(batch, end).map((candidate) async {
          try {
            final exterior = await exteriorRouter.routeBetweenCoordinates(
              latitude,
              longitude,
              candidate.entrance.latitude,
              candidate.entrance.longitude,
            );
            if (!_valid(exterior))
              throw const DirectionsException(
                'El proveedor devolvió una ruta exterior inválida.',
              );
            final last = exterior.coordinates.last;
            final gap = haversineMeters(
              last[1],
              last[0],
              candidate.entrance.latitude,
              candidate.entrance.longitude,
            );
            if (gap > joinToleranceMeters) {
              throw DirectionsException(
                'Mapbox termina a ${gap.toStringAsFixed(1)} m del acceso. Falta verificar la conexión entre la calle y ese nodo; no se dibujará una unión artificial.',
              );
            }
            return (
              candidate: candidate,
              exterior: exterior,
              error: null as String?,
            );
          } on DirectionsException catch (e) {
            return (
              candidate: candidate,
              exterior: null as WalkingRoute?,
              error: e.message,
            );
          } catch (_) {
            return (
              candidate: candidate,
              exterior: null as WalkingRoute?,
              error: 'No se pudo consultar el recorrido exterior.',
            );
          }
        }),
      );
      for (final result in results) {
        final exterior = result.exterior;
        if (exterior == null) {
          notices.add('${result.candidate.name}: ${result.error}');
          continue;
        }
        for (final interior in result.candidate.result.routes) {
          if (interior.route.coordinates.isEmpty) continue;
          // Solo normaliza diferencias submétricas; nunca agrega un conector.
          final points = removeRepeatedPoints([
            ...exterior.coordinates.take(exterior.coordinates.length - 1),
            ...interior.route.coordinates,
          ]);
          routes.add(
            CampusArrivalRoute(
              exterior,
              interior,
              result.candidate.name,
              WalkingRoute(
                points,
                exterior.distance + interior.route.distanceMeters,
                exterior.duration + interior.durationSeconds,
              ),
            ),
          );
        }
      }
    }
    if (routes.isEmpty)
      throw DirectionsException(
        'No se encontró una ruta exterior e interior continua. ${notices.join(' ')}',
      );
    routes.sort((a, b) {
      final time = a.route.duration.compareTo(b.route.duration);
      return time != 0 ? time : a.entrance.id.compareTo(b.entrance.id);
    });
    final seen = <String>{};
    final selected = routes
        .where(
          (r) =>
              seen.add('${r.entrance.id}:${r.interior.edgeIndexes.join(',')}'),
        )
        .take(3)
        .toList();
    return CampusArrivalPlan(
      List.unmodifiable(selected),
      List.unmodifiable(notices),
      truncated: candidates.any((c) => c.result.truncated),
    );
  }

  bool _valid(WalkingRoute route) =>
      route.coordinates.length >= 2 &&
      route.distance.isFinite &&
      route.distance >= 0 &&
      route.duration.isFinite &&
      route.duration >= 0 &&
      route.coordinates.every(
        (p) =>
            p.length == 2 &&
            p[0].isFinite &&
            p[1].isFinite &&
            p[0].abs() <= 180 &&
            p[1].abs() <= 90,
      );
}

bool canTransitionAtEntrance(
  GraphNode entrance,
  double latitude,
  double longitude,
  double accuracyMeters,
) =>
    latitude.isFinite &&
    longitude.isFinite &&
    accuracyMeters.isFinite &&
    accuracyMeters >= 0 &&
    accuracyMeters <= 20 &&
    haversineMeters(
          latitude,
          longitude,
          entrance.latitude,
          entrance.longitude,
        ) <=
        5;
