import 'dart:async';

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
  const CampusArrivalPlan(
    this.routes,
    this.notices, {
    this.truncated = false,
    this.comparing = false,
  });
  final List<CampusArrivalRoute> routes;
  final List<String> notices;
  final bool truncated;
  final bool comparing;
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
  }) => plans(
    data,
    latitude,
    longitude,
    buildingId,
    accuracyMeters: accuracyMeters,
    roomId: roomId,
    accessibleOnly: accessibleOnly,
  ).last;

  Stream<CampusArrivalPlan> plans(
    CampusNavigationData data,
    double latitude,
    double longitude,
    String buildingId, {
    required double accuracyMeters,
    String? roomId,
    bool accessibleOnly = false,
  }) {
    late final StreamController<CampusArrivalPlan> controller;
    var cancelled = false;
    Future<void> run() async {
      try {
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
            <
              ({GraphNode entrance, NodeAlternativesResult result, String name})
            >[];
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
            limit: 1,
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
        var truncated = false;
        CampusArrivalPlan snapshot(bool comparing) {
          routes.sort((a, b) {
            final time = a.route.duration.compareTo(b.route.duration);
            return time != 0 ? time : a.entrance.id.compareTo(b.entrance.id);
          });
          final seen = <String>{};
          return CampusArrivalPlan(
            List.unmodifiable(
              routes
                  .where(
                    (r) => seen.add(
                      '${r.entrance.id}:${r.interior.edgeIndexes.join(',')}',
                    ),
                  )
                  .take(3),
            ),
            List.unmodifiable(notices),
            truncated: truncated,
            comparing: comparing,
          );
        }

        // Cada acceso responde independientemente: no esperar el más lento.
        for (
          var batch = 0;
          batch < candidates.length && !cancelled;
          batch += 3
        ) {
          final end = (batch + 3 < candidates.length)
              ? batch + 3
              : candidates.length;
          await Future.wait(
            candidates.sublist(batch, end).map((candidate) async {
              try {
                final exterior = await exteriorRouter.routeBetweenCoordinates(
                  latitude,
                  longitude,
                  candidate.entrance.latitude,
                  candidate.entrance.longitude,
                );
                if (cancelled) return;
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
                if (gap > joinToleranceMeters)
                  throw DirectionsException(
                    'Mapbox termina a ${gap.toStringAsFixed(1)} m del acceso. Falta verificar la conexión; no se dibujará una unión artificial.',
                  );
                void add(NodeAlternativesResult alternatives) {
                  truncated = truncated || alternatives.truncated;
                  for (final interior in alternatives.routes) {
                    if (interior.route.coordinates.isEmpty) continue;
                    final points = removeRepeatedPoints([
                      ...exterior.coordinates.take(
                        exterior.coordinates.length - 1,
                      ),
                      ...interior.route.coordinates,
                    ]);
                    routes.add(
                      CampusArrivalRoute(
                        exterior,
                        interior,
                        candidate.name,
                        WalkingRoute(
                          points,
                          exterior.distance + interior.route.distanceMeters,
                          exterior.duration + interior.durationSeconds,
                        ),
                      ),
                    );
                  }
                  if (!cancelled) controller.add(snapshot(true));
                }

                add(
                  candidate.result,
                ); // Primera ruta completa antes de buscar alternativas.
                await Future<void>.delayed(Duration.zero);
                if (cancelled) return;
                add(
                  data.alternativesFromCampusEntrance(
                    candidate.entrance.id,
                    buildingId,
                    roomId: roomId,
                    accessibleOnly: accessibleOnly,
                  ),
                );
              } on DirectionsException catch (e) {
                notices.add('${candidate.name}: ${e.message}');
              } catch (_) {
                notices.add(
                  '${candidate.name}: No se pudo consultar el recorrido exterior.',
                );
              }
            }),
          );
        }
        if (cancelled) return;
        if (routes.isEmpty)
          throw DirectionsException(
            'No se encontró una ruta exterior e interior continua. ${notices.join(' ')}',
          );
        controller.add(snapshot(false));
      } catch (error, stack) {
        if (!cancelled) controller.addError(error, stack);
      } finally {
        if (!cancelled) await controller.close();
      }
    }

    controller = StreamController<CampusArrivalPlan>(
      onListen: () => unawaited(run()),
      onCancel: () {
        cancelled = true;
      },
    );
    return controller.stream;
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
