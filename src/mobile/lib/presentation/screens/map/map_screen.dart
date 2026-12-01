import '../../../data/services/recent_position.dart';
import '../../../data/services/campus_arrival_planner.dart';
import '../../../data/services/navigation_survey.dart';
import '../../../data/services/local_navigation_graph_store.dart';

import 'dart:async';

import 'campuses/campus_area_registry.dart';
import '../../widgets/report_location_actions.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/building_model.dart';
import '../../../data/models/campus_model.dart';
import '../../../data/models/campus_location_dto.dart';
import '../../../data/datasources/campus_remote_ds.dart';
import '../../../data/services/walking_directions.dart';
import '../../../data/services/campus_graph_repository.dart';
import '../../../application/navigation/campus_navigation.dart';
import '../../../application/navigation/campus_graph.dart';
import '../../../application/navigation/route_deviation_monitor.dart';
import '../../../domain/entities/building.dart';
import '../../../domain/entities/campus.dart';
import 'widgets/building_detail_sheet.dart';
import 'widgets/campus_search_sheet.dart';
import 'widgets/campus_result_detail.dart';
import 'widgets/campus_map_view.dart';

/// Coordina la selección de campus, las consultas y los paneles.
/// No dibuja teselas ni marcadores: eso corresponde a CampusMapView.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.selectedCampus,
    this.active = true,
    this.directions,
    this.graphRepository,
    this.positionProvider,
    this.positionStreamProvider,
    this.mapBuilder,
  });
  final WalkingDirections? directions;
  final CampusGraphRepository? graphRepository;
  final Future<Position> Function()? positionProvider;
  final Stream<Position> Function()? positionStreamProvider;
  final Widget Function(CampusMapView map)? mapBuilder;
  final bool active;
  final ValueNotifier<Campus?>? selectedCampus;

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  static const String _campusesPath = '/api/campus/campuses';
  static const String _buildingsPath = '/api/campus/buildings';
  static const int _visibleRouteLimit = 2;
  static const Color _primaryColor = Color(0xFF003865);

  final GlobalKey<CampusMapViewState> _mapKey = GlobalKey<CampusMapViewState>();
  List<Campus> _campuses = [];
  Campus? _selectedCampus;
  List<Building> _buildings = [];
  List<StructureLocationDto> _structures = [];
  String? _structuresError;
  int _structureRequest = 0;
  bool _loading = true;
  bool _is3D = true;
  int _campusRequest = 0;
  String? _error;
  bool _loadingBuildings = false;
  int _buildingRequest = 0;
  late final WalkingDirections _directions =
      widget.directions ?? WalkingDirections();
  WalkingRoute? _route;
  Building? _routeOrigin;
  Building? _routeDestination;
  String? _routeDestinationName;
  String? _routeAccessDescription;
  String? _routeRoomId, _routeRoomName;
  int? _routeRoomFloor;
  bool _routeUsesGraph = false;
  List<_MapRouteChoice> _routeAlternatives = [];
  CampusNavigationData? _activeRouteGraph;
  bool _entranceTransitionPrompted = false;
  bool _routeStartReached = false;
  int _selectedAlternative = 0;
  bool _alternativesTruncated = false;
  bool _loadingRoute = false;
  String _routeLoadingLabel = "Buscando ruta...";
  final _recentPosition = RecentPosition();
  final _graphLoads = <String, Future<CampusNavigationData?>>{};
  Future<CampusNavigationData?> _loadGraph(String campusId) async {
    final pending = _graphLoads.putIfAbsent(
      campusId,
      () => (widget.graphRepository ?? const CampusGraphRepository())
          .load(campusId)
          .timeout(const Duration(seconds: 4)),
    );
    try {
      return await pending;
    } catch (_) {
      if (identical(_graphLoads[campusId], pending))
        _graphLoads.remove(campusId);
      rethrow;
    }
  }

  /// Precarga el grafo activo del campus sin bloquear la apertura del mapa.
  /// Si todavía no hay uno activado ni distribuido como asset, la navegación
  /// conserva su comportamiento actual y podrá reintentar al solicitar ruta.
  Future<void> _preloadGraph(String campusId) async {
    try {
      await _loadGraph(campusId);
    } catch (_) {
      // La carga anticipada es oportunista; el error se informa al pedir ruta.
    }
  }

  bool _locating = false;
  int _routeRequest = 0;
  StreamSubscription<Position>? _positionSubscription;
  bool _trackingRequested = false;
  bool _permissionRequested = false;
  final _deviationMonitor = RouteDeviationMonitor();

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _loadCampuses(quiet: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSubscription?.cancel();
    widget.selectedCampus?.removeListener(_externalCampusChanged);
    _routeRequest++;
    LocalNavigationGraphStore.updates.removeListener(_localGraphChanged);
    if (widget.directions == null) _directions.dispose();
    super.dispose();
  }

  void _localGraphChanged() {
    final campusId = LocalNavigationGraphStore.updates.campusId;
    if (campusId == null) return;
    _graphLoads.remove(campusId);
    if (_selectedCampus?.id == campusId && mounted) {
      _clearRoute(restoreCamera: false);
      unawaited(_preloadGraph(campusId));
    }
  }

  void _clearRoute({bool restoreCamera = true}) {
    _routeRequest++;
    setState(() {
      _route = null;
      _routeOrigin = null;
      _routeDestination = null;
      _routeRoomId = null;
      _routeRoomName = null;
      _routeRoomFloor = null;
      _routeDestinationName = null;
      _routeAccessDescription = null;
      _routeUsesGraph = false;
      _routeAlternatives = [];
      _activeRouteGraph = null;
      _entranceTransitionPrompted = false;
      _selectedAlternative = 0;
      _alternativesTruncated = false;
      _deviationMonitor.reset();
      _loadingRoute = false;
    });
    final campus = _selectedCampus;
    if (restoreCamera && campus != null) {
      setState(() => _is3D = true);
      _mapKey.currentState?.restoreCampus3D(campus);
    }
  }

  Future<void> _chooseRoute() async {
    if (_buildings.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Se necesitan al menos dos edificios en este campus.'),
        ),
      );
      return;
    }
    Building? origin = _routeOrigin;
    Building? destination = _routeDestination;
    final selected = await showDialog<List<Building>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Cómo llegar'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Building>(
                  initialValue: origin,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Desde'),
                  items: _buildings
                      .map(
                        (b) => DropdownMenuItem(value: b, child: Text(b.name)),
                      )
                      .toList(),
                  onChanged: (value) => setDialogState(() => origin = value),
                ),
                DropdownButtonFormField<Building>(
                  initialValue: destination,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Hasta'),
                  items: _buildings
                      .map(
                        (b) => DropdownMenuItem(value: b, child: Text(b.name)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => destination = value),
                ),
                if (origin != null && origin?.id == destination?.id)
                  const Text('Selecciona dos edificios distintos.'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed:
                    origin == null ||
                        destination == null ||
                        origin?.id == destination?.id
                    ? null
                    : () => Navigator.pop(context, [origin!, destination!]),
                child: const Text('Ver ruta'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted ||
        selected == null ||
        selected.first.campusId != _selectedCampus?.id)
      return;
    final request = ++_routeRequest;
    setState(() {
      _loadingRoute = true;
      _route = null;
      _routeRoomId = null;
      _routeRoomName = null;
      _routeRoomFloor = null;
      _routeOrigin = selected[0];
      _routeDestination = selected[1];
      _routeDestinationName = selected[1].name;
      _routeUsesGraph = false;
      _routeAccessDescription = null;
      _routeAlternatives = [];
      _activeRouteGraph = null;
      _entranceTransitionPrompted = false;
      _selectedAlternative = 0;
      _alternativesTruncated = false;
    });
    try {
      final graph = await _loadGraph(selected[0].campusId);
      if (!mounted || request != _routeRequest) return;
      WalkingRoute route;
      if (graph == null) {
        route = await _directions.route(selected[0], selected[1]);
      } else {
        final result = graph.alternativesBetweenBuildings(
          selected[0].id,
          selected[1].id,
        );
        if (result.routes.isEmpty ||
            result.routes.first.accessRoute.route.coordinates.length < 2) {
          throw const DirectionsException(
            'No hay una ruta completa entre accesos habilitados de esos edificios.',
          );
        }
        final selectedRoute = result.routes.first;
        final accessRoute = selectedRoute.accessRoute;
        route = WalkingRoute(
          accessRoute.route.coordinates,
          accessRoute.route.distanceMeters,
          selectedRoute.durationSeconds,
        );
        _routeUsesGraph = true;
        _routeAlternatives = result.routes
            .take(_visibleRouteLimit)
            .map(_MapRouteChoice.fromGraph)
            .toList();
        _alternativesTruncated = result.truncated;
        _routeAccessDescription =
            '${accessRoute.origin.name} → ${accessRoute.destination.name}. La ruta empieza y termina en los accesos.';
      }
      if (!mounted || request != _routeRequest) return;
      setState(() {
        _route = route;
        _loadingRoute = false;
      });
      _mapKey.currentState?.fitRoute(route.coordinates);
    } on DirectionsException catch (error) {
      if (!mounted || request != _routeRequest) return;
      setState(() => _loadingRoute = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted || request != _routeRequest) return;
      setState(() => _loadingRoute = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo cargar la red de navegación del campus.'),
        ),
      );
    }
  }

  String _destinationDescription(
    BuildingAccess destination,
    bool interiorAvailable,
  ) {
    if (_routeRoomId == null) return 'La ruta termina en ${destination.name}.';
    final room =
        '${_routeRoomName ?? "Sala seleccionada"}${_routeRoomFloor == null ? "" : " · piso $_routeRoomFloor"}';
    return interiorAvailable
        ? 'Recorrido hasta $room por conexiones interiores registradas.'
        : 'Hasta ${destination.name}. Destino: $room. Navegación interior no disponible en esta red.';
  }

  String _describeChoice(_MapRouteChoice choice) =>
      '${choice.originLabel}. ${_destinationDescription(choice.destination, choice.interiorAvailable)}';

  void _selectAlternative(int index) {
    if (index < 0 || index >= _routeAlternatives.length) return;
    final choice = _routeAlternatives[index];
    setState(() {
      _selectedAlternative = index;
      _route = choice.route;
      _routeAccessDescription = _describeChoice(choice);
      _entranceTransitionPrompted = false;
    });
    _mapKey.currentState?.fitRoute(
      choice.route.coordinates,
      includeLocation:
          choice.approachDistanceMeters != null && !_routeStartReached,
    );
  }

  String _routeSegmentSummary(_MapRouteChoice route) {
    const labels = {
      'walkway': 'camino peatonal',
      'path': 'sendero',
      'stairs': 'escaleras',
      'staircase': 'escaleras',
      'ramp': 'rampa',
      'corridor': 'pasillo',
      'elevator': 'ascensor',
      'indoor': 'interior',
      'shortcut': 'atajo',
      'plaza': 'plaza',
    };
    return [...route.segmentTypes.map((t) => labels[t] ?? 'tramo registrado')]
        .join(' → ');
  }

  void _showRouteDetails() {
    final destination = _routeDestinationName;
    final description =
        _routeAccessDescription ??
        'Recorrido exterior aproximado. La entrada y el acceso interior no están verificados.';
    final segments = _routeAlternatives.isEmpty
        ? null
        : _routeSegmentSummary(_routeAlternatives[_selectedAlternative]);
    final truncated = _alternativesTruncated;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          destination == null ? 'Detalles de la ruta' : 'Ruta a $destination',
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            if (segments != null && segments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Tramos: $segments'),
            ],
            if (truncated) ...[
              const SizedBox(height: 8),
              const Text(
                'La búsqueda se detuvo antes de explorar todas las alternativas.',
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmGraphStart(double distance) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirmar acceso al camino'),
          content: Text(
            'La ruta interna comienza a ${distance.toStringAsFixed(1)} m de tu ubicación estimada. ¿Puedes acceder sin cruzar muros, agua ni zonas restringidas?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sí'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _tryEnterCampusGraph(Position position) async {
    final graph = _activeRouteGraph, destination = _routeDestination;
    if (graph == null ||
        destination == null ||
        _entranceTransitionPrompted ||
        _loadingRoute)
      return;
    final candidate = graph.alternativesFromLocation(
      position.latitude,
      position.longitude,
      destination.id,
      accuracyMeters: position.accuracy,
      segmentAccessConfirmed: true,
      roomId: _routeRoomId,
    );
    if (candidate == null || candidate.result.routes.isEmpty) return;
    _entranceTransitionPrompted = true;
    final request = _routeRequest;
    final confirmed = await _confirmGraphStart(
      candidate.projection.distanceMeters,
    );
    if (!mounted || request != _routeRequest || !confirmed) return;
    await _routeToLocation(
      _routeDestinationName ?? destination.name,
      destination.latitude,
      destination.longitude,
      building: destination,
      roomId: _routeRoomId,
      roomName: _routeRoomName,
      roomFloor: _routeRoomFloor,
      originPosition: position,
      segmentConfirmed: true,
    );
  }

  Future<void> _ensureLocationAccess() async {
    if (widget.positionProvider != null) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      _recentPosition.clear();
      throw const DirectionsException('Activa la ubicación del dispositivo.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && !_permissionRequested) {
      _permissionRequested = true;
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      _recentPosition.clear();
      throw DirectionsException(
        permission == LocationPermission.deniedForever
            ? 'Activa el permiso de ubicación en los ajustes del dispositivo o del navegador.'
            : 'Necesitamos permiso de ubicación para continuar.',
      );
    }
  }

  Future<Position> _currentPosition() {
    Future<Position> acquire() async {
      await _ensureLocationAccess();
      return _recentPosition.get(
        widget.positionProvider ??
            () => Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                timeLimit: Duration(seconds: 8),
              ),
            ),
      );
    }

    return acquire().timeout(const Duration(seconds: 8));
  }

  Future<void> _locateMe() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      await _ensureLocationAccess();
      final last = _recentPosition.cached(
        maximumAge: const Duration(seconds: 60),
      );
      final fresh = _recentPosition.cached();
      final position = last ?? await _currentPosition();
      if (last != null && fresh == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mostrando última ubicación; actualizando GPS…'),
          ),
        );
        unawaited(
          _currentPosition()
              .then((updated) {
                if (mounted)
                  _mapKey.currentState?.updateUserLocation(
                    updated.latitude,
                    updated.longitude,
                  );
              })
              .catchError((Object error) {
                if (mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'No se pudo actualizar el GPS. La última ubicación no se usará para iniciar una ruta.',
                      ),
                    ),
                  );
              }),
        );
      }
      if (!mounted) return;
      _trackingRequested = true;
      _startPositionTracking();
      await _mapKey.currentState?.focusOnLocation(
        position.latitude,
        position.longitude,
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is DirectionsException
          ? error.message
          : 'No se pudo obtener tu ubicación. Inténtalo nuevamente.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _startPositionTracking() {
    if (_positionSubscription != null) return;
    _positionSubscription =
        (widget.positionStreamProvider?.call() ??
                Geolocator.getPositionStream(
                  locationSettings: const LocationSettings(distanceFilter: 10),
                ))
            .listen(
              (position) {
                _recentPosition.record(position);
                if (mounted) {
                  _mapKey.currentState?.updateUserLocation(
                    position.latitude,
                    position.longitude,
                  );
                  _checkRouteDeviation(position);
                }
              },
              onError: (Object error) {
                _recentPosition.clear();
                _positionSubscription?.cancel();
                _positionSubscription = null;
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'No se pudo actualizar la ubicación. Inténtalo nuevamente.',
                      ),
                    ),
                  );
                }
              },
            );
  }

  void _checkRouteDeviation(Position position) {
    final route = _route;
    final destination = _routeDestination;
    if (!_routeUsesGraph ||
        _routeOrigin != null ||
        route == null ||
        destination == null ||
        _loadingRoute ||
        !position.accuracy.isFinite ||
        position.accuracy < 0 ||
        position.accuracy > 20)
      return;
    final choice = _routeAlternatives.isEmpty
        ? null
        : _routeAlternatives[_selectedAlternative];
    final entrance = choice?.campusEntrance;
    if (entrance != null &&
        !_entranceTransitionPrompted &&
        canTransitionAtEntrance(
          entrance,
          position.latitude,
          position.longitude,
          position.accuracy,
        )) {
      unawaited(_tryEnterCampusGraph(position));
      return;
    }
    if (choice?.startsAtEntrance ?? false) return;
    final distance = distanceToPolylineMeters(
      position.latitude,
      position.longitude,
      route.coordinates,
    );
    if (choice?.approachDistanceMeters != null && !_routeStartReached) {
      if (distance <= 5) setState(() => _routeStartReached = true);
      return;
    }
    if (!_deviationMonitor.sample(
      distanceMeters: distance,
      accuracyMeters: position.accuracy,
      now: DateTime.now(),
    ))
      return;
    unawaited(
      _routeToLocation(
        _routeDestinationName ?? destination.name,
        destination.latitude,
        destination.longitude,
        building: destination,
        originPosition: position,
        roomId: _routeRoomId,
        roomName: _routeRoomName,
        roomFloor: _routeRoomFloor,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _trackingRequested) {
      _recentPosition.clear();
      _resumeTracking();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _positionSubscription?.cancel();
      _positionSubscription = null;
    }
  }

  Future<void> _resumeTracking() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    final permission = await Geolocator.checkPermission();
    if (!mounted) return;
    if (enabled &&
        (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse)) {
      _startPositionTracking();
    }
  }

  Future<void> _routeFromLocation(Building destination) => _routeToLocation(
    destination.name,
    destination.latitude,
    destination.longitude,
    building: destination,
  );

  Future<void> _chooseEntranceOrigin({CampusNavigationData? graph}) async {
    final destination = _routeDestination;
    if (destination == null) return;
    final request = ++_routeRequest;
    setState(() {
      _loadingRoute = true;
      _routeLoadingLabel = 'Cargando entradas…';
    });
    try {
      final data = graph ?? await _loadGraph(destination.campusId);
      if (!mounted || request != _routeRequest) return;
      if (data == null)
        throw const DirectionsException(
          'Activa un grafo del campus para elegir una entrada.',
        );
      final entrances = data.graph.nodes.values
          .where((n) => n.type.toLowerCase() == 'campusentrance')
          .toList();
      if (entrances.isEmpty)
        throw const DirectionsException(
          'El grafo no tiene nodos de entrada al campus.',
        );
      setState(() => _loadingRoute = false);
      final selected = await showDialog<GraphNode>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Elegir entrada del campus'),
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'El recorrido comienza en esta entrada. No necesitas GPS para ver la ruta interior.',
              ),
            ),
            for (var i = 0; i < entrances.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, entrances[i]),
                child: Text(entrances[i].name ?? 'Entrada ${i + 1}'),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
      if (!mounted || request != _routeRequest) return;
      if (selected == null) {
        _clearRoute();
        return;
      }
      final result = data.alternativesFromCampusEntrance(
        selected.id,
        destination.id,
        roomId: _routeRoomId,
      );
      if (result.routes.isEmpty)
        throw const DirectionsException(
          'Esta entrada no tiene una ruta conectada con el destino. Prueba otra entrada.',
        );
      final choices = result.routes
          .take(_visibleRouteLimit)
          .map(_MapRouteChoice.fromNode)
          .toList();
      setState(() {
        _routeAlternatives = choices;
        _selectedAlternative = 0;
        _route = choices.first.route;
        _activeRouteGraph = data;
        _routeUsesGraph = true;
        _loadingRoute = false;
        _alternativesTruncated = result.truncated;
        _entranceTransitionPrompted = false;
        _routeAccessDescription = _describeChoice(choices.first);
      });
      _mapKey.currentState?.fitRoute(choices.first.route.coordinates);
    } catch (error) {
      if (!mounted || request != _routeRequest) return;
      setState(() => _loadingRoute = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is DirectionsException
                ? error.message
                : 'No se pudo cargar la red del campus. Vuelve a intentarlo.',
          ),
        ),
      );
    }
  }

  Future<void> _routeToLocation(
    String name,
    double latitude,
    double longitude, {
    Building? building,
    String? roomId,
    String? roomName,
    int? roomFloor,
    Position? originPosition,
    bool segmentConfirmed = false,
  }) async {
    final request = ++_routeRequest;
    setState(() {
      _loadingRoute = true;
      _route = null;
      _routeOrigin = null;
      _routeRoomId = roomId;
      _routeRoomName = roomName;
      _routeRoomFloor = roomFloor;
      _routeDestination = building;
      _routeDestinationName = name;
      _routeUsesGraph = false;
      _routeAccessDescription = null;
      _routeAlternatives = [];
      _activeRouteGraph = null;
      _entranceTransitionPrompted = false;
      _routeStartReached = false;
      _selectedAlternative = 0;
      _alternativesTruncated = false;
    });
    try {
      setState(() => _routeLoadingLabel = 'Cargando red del campus…');
      final graph = building == null
          ? null
          : await _loadGraph(building.campusId);
      if (!mounted || request != _routeRequest) return;
      setState(() {
        _activeRouteGraph = graph;
        _routeLoadingLabel = 'Obteniendo ubicación…';
      });
      Position position;
      try {
        position = originPosition ?? await _currentPosition();
      } catch (error) {
        if (mounted && request == _routeRequest && graph != null) {
          await _chooseEntranceOrigin(graph: graph);
          return;
        }
        if (error is DirectionsException) rethrow;
        throw DirectionsException(
          error is TimeoutException
              ? 'El GPS no respondió a tiempo. Reintenta o activa un grafo para elegir una entrada sin GPS.'
              : 'No se pudo obtener la ubicación. Activa un grafo para elegir una entrada sin GPS.',
        );
      }
      if (!mounted || request != _routeRequest) return;
      _trackingRequested = true;
      _startPositionTracking();
      final update = _mapKey.currentState?.updateUserLocation(
        position.latitude,
        position.longitude,
      );
      if (update != null)
        unawaited(
          update.timeout(const Duration(seconds: 2)).catchError((Object error) {
            debugPrint(
              '[UCT Navigation] No se pudo actualizar el marcador de ubicación.',
            );
          }),
        );
      setState(() => _routeLoadingLabel = 'Calculando recorrido del campus…');
      WalkingRoute route;
      if (graph == null) {
        route = await _directions.routeBetweenCoordinates(
          position.latitude,
          position.longitude,
          latitude,
          longitude,
        );
        if (roomId != null)
          _routeAccessDescription =
              'Destino: ${roomName ?? "Sala seleccionada"}${roomFloor == null ? "" : " · piso $roomFloor"}. El proveedor aproxima la llegada al edificio; la navegación interior no está disponible.';
      } else {
        final survey = await NavigationSurvey.load(building!.campusId);
        if (!mounted || request != _routeRequest) return;
        final outside =
            !segmentConfirmed &&
            position.accuracy.isFinite &&
            position.accuracy >= 0 &&
            position.accuracy <= 20 &&
            survey.boundary.isNotEmpty &&
            !survey.contains(position.latitude, position.longitude);
        if (outside) {
          final result = graph.routesFromNearestEntrance(
            position.latitude,
            position.longitude,
            building.id,
            roomId: roomId,
          );
          if (result.routes.isEmpty)
            throw const DirectionsException(
              'No hay una entrada del campus conectada con este destino. Revisa los nodos de entrada y sus caminos.',
            );
          _routeAlternatives = result.routes
              .take(_visibleRouteLimit)
              .map(_MapRouteChoice.fromNode)
              .toList();
          _alternativesTruncated = result.truncated;
        } else {
          final candidate = graph.alternativesFromLocation(
            position.latitude,
            position.longitude,
            building.id,
            accuracyMeters: position.accuracy,
            segmentAccessConfirmed: true,
            roomId: roomId,
          );
          if (candidate != null &&
              candidate.result.routes.isNotEmpty &&
              candidate
                      .result
                      .routes
                      .first
                      .accessRoute
                      .route
                      .coordinates
                      .length >=
                  2) {
            final confirmed =
                segmentConfirmed ||
                await _confirmGraphStart(candidate.projection.distanceMeters);
            if (!mounted || request != _routeRequest) return;
            if (!confirmed) {
              setState(() => _loadingRoute = false);
              return;
            }
            _routeAlternatives = candidate.result.routes
                .take(_visibleRouteLimit)
                .map(_MapRouteChoice.fromGraph)
                .toList();
            _alternativesTruncated = candidate.result.truncated;
          } else {
            final result = graph.routesFromNearestOutdoorNode(
              position.latitude,
              position.longitude,
              building.id,
              roomId: roomId,
              limit: _visibleRouteLimit,
            );
            if (result.routes.isEmpty) {
              throw const DirectionsException(
                'No hay un punto de inicio conectado con este destino.',
              );
            }
            final node = result.routes.first.originNode;
            final distance = haversineMeters(
              position.latitude,
              position.longitude,
              node.latitude,
              node.longitude,
            ).round();
            _routeAlternatives = result.routes
                .map(
                  (route) => _MapRouteChoice.fromNode(
                    route,
                    approachDistanceMeters: distance,
                  ),
                )
                .toList();
            _alternativesTruncated = result.truncated;
          }
        }

        route = _routeAlternatives.first.route;
        _activeRouteGraph = graph;
        _routeUsesGraph = true;
        _routeAccessDescription = _describeChoice(_routeAlternatives.first);
      }
      if (!mounted || request != _routeRequest) return;
      setState(() {
        _route = route;
        _loadingRoute = false;
      });
      _mapKey.currentState?.fitRoute(
        route.coordinates,
        includeLocation:
            _routeAlternatives.isNotEmpty &&
            _routeAlternatives.first.approachDistanceMeters != null,
      );
    } catch (error) {
      if (!mounted || request != _routeRequest) return;
      setState(() {
        _loadingRoute = false;
      });
      final message = error is DirectionsException
          ? error.message
          : 'No se pudo obtener la ubicación o calcular la ruta. Revisa permisos y conexión.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  void initState() {
    super.initState();
    LocalNavigationGraphStore.updates.addListener(_localGraphChanged);
    WidgetsBinding.instance.addObserver(this);
    widget.selectedCampus?.addListener(_externalCampusChanged);
    ApiClientProvider.session.ready.then((_) {
      if (mounted) _loadCampuses();
    });
  }

  Future<void> _openCampusSearch() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CampusSearchSheet(
        buildings: _buildings,
        structures: _structures,
        onSelected: (result) => showCampusResultDetail(
          context,
          result,
          onDirections: (selected) {
            final b = selected.building;
            if (b != null)
              _routeToLocation(
                selected.roomCode ?? b.name,
                b.latitude,
                b.longitude,
                building: b,
                roomId: selected.roomId,
                roomName: selected.roomCode,
                roomFloor: selected.roomFloor,
              );
          },
        ),
      ),
    );
  }

  Future<List<Campus>> _fetchCampuses() async {
    final json = await ApiClientProvider.apiClient.getJson<List<dynamic>>(
      _campusesPath,
    );
    return json
        .whereType<Map<String, dynamic>>()
        .map(CampusModel.fromJson)
        .toList();
  }

  Future<List<Building>> _fetchBuildings(String campusId) async {
    final json = await ApiClientProvider.apiClient.getJson<List<dynamic>>(
      _buildingsPath,
      queryParameters: {'campusId': campusId},
    );
    return json
        .whereType<Map<String, dynamic>>()
        .map(BuildingModel.fromJson)
        .toList();
  }

  Future<void> _loadCampuses({bool quiet = false}) async {
    final request = ++_campusRequest;
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    List<Campus> campuses;
    try {
      campuses = await _fetchCampuses();
    } catch (error) {
      if (!mounted || request != _campusRequest) return;
      debugPrint('[UCT Map] Error al cargar campus: $error');
      setState(() {
        _loading = false;
        _error = _errorMessage(error, 'campus');
      });
      return;
    }
    if (!mounted || request != _campusRequest) return;
    final currentId = widget.selectedCampus?.value?.id ?? _selectedCampus?.id;
    final selected = selectInitialCampus(campuses, selectedId: currentId);
    final previous = _selectedCampus;
    final cameraChanged =
        previous?.id != selected?.id ||
        previous?.pitch != selected?.pitch ||
        previous?.bearing != selected?.bearing ||
        previous?.zoom != selected?.zoom;
    setState(() {
      _campuses = campuses;
      _selectedCampus = selected;
      if (cameraChanged)
        _is3D =
            (selected?.pitch ??
                (selected == null ? 50 : areaForCampus(selected).pitch)) >
            0;
      if (!quiet || previous?.id != selected?.id) _buildings = [];
      _loading = false;
    });
    if (selected != null) {
      widget.selectedCampus?.value = selected;
      unawaited(_preloadGraph(selected.id));
      _loadStructures(
        selected.id,
        preserve: quiet && previous?.id == selected.id,
      );
      await _loadBuildings(selected.id);
    }
  }

  Future<void> _loadStructures(String campusId, {bool preserve = false}) async {
    final request = ++_structureRequest;
    setState(() {
      if (!preserve) _structures = [];
      _structuresError = null;
    });
    try {
      final structures = await CampusRemoteDataSource().getStructureLocations(
        campusId: campusId,
      );
      if (!mounted ||
          request != _structureRequest ||
          _selectedCampus?.id != campusId)
        return;
      setState(() => _structures = structures);
    } catch (_) {
      if (!mounted ||
          request != _structureRequest ||
          _selectedCampus?.id != campusId)
        return;
      setState(
        () => _structuresError =
            'No se pudieron cargar los servicios del campus.',
      );
    }
  }

  void _showStructureDetail(StructureLocationDto structure) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                structure.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _primaryColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                structure.categoryName.isEmpty
                    ? 'Servicio del campus'
                    : structure.categoryName,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _routeToLocation(
                      structure.name,
                      structure.location.latitude,
                      structure.location.longitude,
                    );
                  },
                  icon: const Icon(Icons.directions_walk),
                  label: const Text('Cómo llegar'),
                ),
              ),
              const SizedBox(height: 12),
              ReportLocationActions(
                locationId: structure.id,
                campusId: structure.campusId,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadBuildings(String campusId) async {
    final request = ++_buildingRequest;
    setState(() {
      _loadingBuildings = true;
      _error = null;
    });
    try {
      final buildings = await _fetchBuildings(campusId);
      if (!mounted ||
          request != _buildingRequest ||
          _selectedCampus?.id != campusId) {
        return;
      }
      setState(() {
        _buildings = buildings;
        _loadingBuildings = false;
      });
    } catch (error) {
      debugPrint('[UCT Map] Error al cargar edificios: $error');
      if (mounted &&
          request == _buildingRequest &&
          _selectedCampus?.id == campusId) {
        setState(() {
          _buildings = [];
          _loadingBuildings = false;
          _error = _errorMessage(error, 'edificios');
        });
      }
    }
  }

  String _errorMessage(Object error, String item) {
    if (error is NetworkException) {
      return 'No se pudo conectar al servidor para cargar $item.';
    }
    if (error is ApiException &&
        (error.statusCode == 401 || error.statusCode == 403)) {
      return 'No tienes acceso para cargar $item. Revisa tu sesión.';
    }
    return 'No se pudieron cargar $item. Revisa el servidor e intenta nuevamente.';
  }

  void _selectCampus(Campus campus) {
    Navigator.pop(context);
    _changeCampus(campus);
  }

  void _externalCampusChanged() {
    final campus = widget.selectedCampus?.value;
    if (campus != null && campus.id != _selectedCampus?.id)
      _changeCampus(campus);
  }

  void _changeCampus(Campus campus) {
    if (campus.id == _selectedCampus?.id) return;
    _clearRoute(restoreCamera: false);
    setState(() {
      _selectedCampus = campus;
      _is3D = (campus.pitch ?? areaForCampus(campus).pitch) > 0;
      _buildings = [];
    });
    unawaited(_preloadGraph(campus.id));
    _loadBuildings(campus.id);
    _loadStructures(campus.id);
    widget.selectedCampus?.value = campus;
  }

  @override
  Widget build(BuildContext context) {
    final campus = _selectedCampus;
    return Stack(
      children: [
        Builder(
          builder: (_) {
            final map = CampusMapView(
              key: _mapKey,
              campus: campus,
              buildings: _buildings,
              structures: _structures,
              onStructureTap: _showStructureDetail,
              routeCoordinates: _route?.coordinates,
              routeOriginBuildingId: _routeOrigin?.id,
              routeDestinationBuildingId: _routeDestination?.id,
              alternativeRouteCoordinates: [
                for (var i = 0; i < _routeAlternatives.length; i++)
                  if (i != _selectedAlternative)
                    _routeAlternatives[i].route.coordinates,
              ],
              onCampusTap: _showCampusInfo,
              onBuildingTap: (number, building) => showBuildingDetailSheet(
                context,
                number,
                building,
                campusId: _selectedCampus?.id,
                onDirections: () => _routeFromLocation(building),
              ),
            );
            return widget.mapBuilder?.call(map) ?? map;
          },
        ),
        Positioned(
          top: 12,
          left: 16,
          right: 16,
          child: Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.location_city, color: _primaryColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      campus?.name ?? 'Cargando campus...',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down),
                    tooltip: 'Cambiar Campus',
                    onPressed: _campuses.isEmpty
                        ? null
                        : () => _showCampusSelector(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_loading)
          const Positioned(
            top: 80,
            left: 0,
            right: 0,
            child: Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text('Cargando campus...'),
                ),
              ),
            ),
          ),
        if (_error != null)
          Positioned(
            top: 155,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(child: Text(_error!)),
                    TextButton(
                      onPressed: () {
                        final campus = _selectedCampus;
                        if (campus == null) {
                          _loadCampuses();
                        } else {
                          _loadBuildings(campus.id);
                        }
                      },
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_loadingBuildings)
          const Positioned(
            top: 155,
            left: 16,
            right: 16,
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_structuresError != null)
          Positioned(
            top: 205,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(child: Text(_structuresError!)),
                    TextButton(
                      onPressed: campus == null
                          ? null
                          : () => _loadStructures(campus.id),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          top: 88,
          left: 16,
          right: 16,
          child: FilledButton.icon(
            onPressed: _openCampusSearch,
            icon: const Icon(Icons.search),
            label: const Text('Buscar edificio o sala'),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryColor,
              foregroundColor: Colors.white,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 0,
          bottom: 24,
          child: Align(
            alignment: Alignment.bottomRight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Wrap(
                  direction: _route == null && !_loadingRoute
                      ? Axis.vertical
                      : Axis.horizontal,
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'map_layers',
                      backgroundColor: Colors.white,
                      foregroundColor: _primaryColor,
                      onPressed: () async {
                        try {
                          final is3D = await _mapKey.currentState
                              ?.toggleDimension();
                          if (mounted && is3D != null) {
                            setState(() => _is3D = is3D);
                          }
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'No se pudo cambiar la vista del mapa. Reintenta.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                      tooltip: _is3D
                          ? 'Cambiar a vista 2D'
                          : 'Cambiar a vista 3D',
                      child: Text(
                        _is3D ? '3D' : '2D',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    FloatingActionButton(
                      heroTag: 'map_gps',
                      backgroundColor: _primaryColor,
                      foregroundColor: Colors.white,
                      onPressed: _locating ? null : _locateMe,
                      tooltip: 'Mi ubicación',
                      child: _locating
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.my_location),
                    ),
                  ],
                ),
                if (_route != null || _loadingRoute) ...[
                  const SizedBox(height: 4),
                  Flexible(child: _buildRoutePanel(context)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoutePanel(BuildContext context) {
    final theme = Theme.of(context);
    final route = _route;
    final choice = _routeAlternatives.isEmpty
        ? null
        : _routeAlternatives[_selectedAlternative];
    final fromEntrance = choice?.startsAtEntrance ?? false;
    final approachDistance = choice?.approachDistanceMeters;
    final origin = _routeOrigin?.name ?? choice?.startName ?? 'Mi ubicación';

    return SizedBox(
      width: double.infinity,
      child: Card(
        elevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_loadingRoute) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text(_routeLoadingLabel)),
                  ],
                ),
                if (_activeRouteGraph != null && _routeDestination != null)
                  TextButton.icon(
                    onPressed: () =>
                        _chooseEntranceOrigin(graph: _activeRouteGraph),
                    icon: const Icon(Icons.door_front_door_outlined),
                    label: const Text('Elegir entrada sin GPS'),
                  ),
              ],
              if (route != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _routeUsesGraph && choice == null
                                ? 'Ruta del campus'
                                : '${(route.duration / 60).ceil()} min',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: _primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            route.distance >= 1000
                                ? '${(route.distance / 1000).toStringAsFixed(1)} km a pie'
                                : '${route.distance.round()} m a pie',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Detalles de la ruta',
                      onPressed: _showRouteDetails,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFFFCD00),
                        foregroundColor: _primaryColor,
                      ),
                      icon: const Icon(Icons.info_outline),
                    ),
                  ],
                ),
                Text(
                  '$origin → ${_routeDestinationName ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                if (fromEntrance ||
                    (approachDistance != null && !_routeStartReached))
                  Text(
                    fromEntrance
                        ? 'Solo desde la entrada del campus'
                        : 'Ve al punto dorado · $approachDistance m en línea recta',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (_routeAlternatives.length > 1)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < _routeAlternatives.length; i++)
                        ChoiceChip(
                          label: Text(
                            'Ruta ${i + 1}: ${(_routeAlternatives[i].route.duration / 60).ceil()} min',
                          ),
                          selected: i == _selectedAlternative,
                          onSelected: (_) => _selectAlternative(i),
                        ),
                    ],
                  ),
              ],
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _clearRoute,
                        child: const Text(
                          'Cancelar ruta',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    if (!_loadingRoute) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _primaryColor,
                          ),
                          onPressed: _chooseRoute,
                          child: const Text(
                            'Cambiar ruta',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCampusInfo(Campus campus) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.school, color: _primaryColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    campus.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(campus.address),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showCampusSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Selecciona un Campus',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ..._campuses.map((campus) {
              final isSelected = campus.id == _selectedCampus?.id;
              return ListTile(
                leading: Icon(
                  isSelected ? Icons.location_on : Icons.location_on_outlined,
                  color: isSelected ? _primaryColor : null,
                ),
                title: Text(
                  campus.name,
                  style: TextStyle(
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                subtitle: Text(campus.address),
                trailing: isSelected
                    ? const Icon(Icons.check, color: Colors.green)
                    : null,
                onTap: () => _selectCampus(campus),
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// Adaptador de presentación: conserva el mismo renderer para rutas internas y combinadas.
class _MapRouteChoice {
  const _MapRouteChoice(
    this.route,
    this.destination,
    this.interiorAvailable,
    this.originLabel,
    this.segmentTypes, {
    this.startNode,
    this.approachDistanceMeters,
  });
  final WalkingRoute route;
  final BuildingAccess destination;
  final bool interiorAvailable;
  final String originLabel;
  final List<String> segmentTypes;
  final GraphNode? startNode;
  final int? approachDistanceMeters;
  bool get startsAtEntrance =>
      startNode != null && approachDistanceMeters == null;
  GraphNode? get campusEntrance => startsAtEntrance ? startNode : null;
  String? get startName =>
      startNode?.name ??
      (startsAtEntrance
          ? 'Entrada del campus'
          : approachDistanceMeters != null
          ? 'Inicio marcado'
          : null);
  factory _MapRouteChoice.fromGraph(RouteAlternative source) => _MapRouteChoice(
    WalkingRoute(
      source.accessRoute.route.coordinates,
      source.accessRoute.route.distanceMeters,
      source.durationSeconds,
    ),
    source.accessRoute.destination,
    source.accessRoute.interiorAvailable,
    '${source.accessRoute.origin.name} → ${source.accessRoute.destination.name}',
    source.segmentTypes,
  );
  factory _MapRouteChoice.fromNode(
    NodeRouteAlternative source, {
    int? approachDistanceMeters,
  }) {
    final origin =
        source.originNode.name ??
        (approachDistanceMeters == null
            ? 'la entrada del campus'
            : 'el inicio marcado');
    return _MapRouteChoice(
      WalkingRoute(
        source.route.coordinates,
        source.route.distanceMeters,
        source.durationSeconds,
      ),
      source.destination,
      source.interiorAvailable,
      'Recorrido desde $origin; no incluye el trayecto desde tu ubicación',
      source.segmentTypes,
      startNode: source.originNode,
      approachDistanceMeters: approachDistanceMeters,
    );
  }
}
