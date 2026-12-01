import '../../../../application/navigation/building_reference_number.dart';

import 'dart:math' as math;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import '../../../../domain/entities/building.dart';
import '../../../../domain/entities/campus.dart';
import '../../../../data/models/campus_location_dto.dart';
import '../../../../data/services/campus_building_footprints.dart';
import '../../../../data/services/campus_visual_repository.dart';
import '../campuses/campus_area_registry.dart';
import '../campuses/campus_camera_policy.dart';
import '../campuses/campus_map_appearance.dart';

/// Vista cartografica independiente del orquestador MapScreen.
/// Mapbox v3 usa fuentes/capas GeoJSON en vez de AnnotationManager
/// para que los marcadores funcionen tambien en Flutter Web.
class CampusMapView extends StatefulWidget {
  const CampusMapView({
    super.key,
    required this.campus,
    required this.buildings,
    required this.onCampusTap,
    required this.onBuildingTap,
    required this.structures,
    required this.onStructureTap,
    this.routeCoordinates,
    this.alternativeRouteCoordinates = const [],
    this.routeOriginBuildingId,
    this.routeDestinationBuildingId,
    this.onReady,
    this.focusLocation,
    this.editorGeoJson,
    this.onEditorMapTap,
    this.onEditorNodeTap,
    this.onEditorEdgeTap,
  });

  final void Function(CampusMapViewState)? onReady;
  final CampusCoordinateDto? focusLocation;

  /// Capas de herramientas exclusivas de la pantalla de edición.
  final String? editorGeoJson;
  final ValueChanged<CampusCoordinateDto>? onEditorMapTap;
  final ValueChanged<String>? onEditorNodeTap;
  final void Function(String id, CampusCoordinateDto point)? onEditorEdgeTap;
  final Campus? campus;
  final List<Building> buildings;
  final List<StructureLocationDto> structures;
  final ValueChanged<StructureLocationDto> onStructureTap;
  final ValueChanged<Campus> onCampusTap;
  final void Function(int number, Building building) onBuildingTap;
  final List<List<double>>? routeCoordinates;
  final List<List<List<double>>> alternativeRouteCoordinates;
  final String? routeOriginBuildingId;
  final String? routeDestinationBuildingId;

  @override
  State<CampusMapView> createState() => CampusMapViewState();
}

class CampusMapViewState extends State<CampusMapView> {
  static const _campusSourceId = 'uct-campus-source';
  static const _buildingSourceId = 'uct-building-source';
  static const _routeSourceId = 'uct-route-source';
  static const _alternativeRouteSourceId = 'uct-route-alternatives';
  static const _customBuildingSourceId = 'uct-verified-building-footprints';
  static const _locationSourceId = 'uct-location-source';
  static const _structureSourceId = 'uct-structure-source';
  static const _structureLayerId = 'uct-structure-circles';
  static const _buildingCircleLayerId = 'uct-building-circles';
  static const _buildingTextLayerId = 'uct-building-numbers';
  static const _campusLayerId = 'uct-campus-circle';
  static const _campusTextLayerId = 'uct-campus-icon';
  static const _campusLogoId = 'uct-campus-logo';
  static const _visualSourceId = 'uct-campus-visuals';
  static const _referenceCircleId = 'uct-campus-reference-circles';
  static const _referenceTextId = 'uct-campus-reference-numbers';
  static const _rukaCircleId = 'uct-ruka-reference-circle';
  static const _rukaTextId = 'uct-ruka-reference-number';

  static const _blue = 0xFF003865;
  static const _yellow = 0xFFEAA221;

  void focusOnBuilding(Building building) {
    final campus = widget.campus;
    if (campus == null || _map == null) return;
    final area = areaForCampus(campus);
    final zoom = 18.5 < area.maxZoom ? 18.5 : area.maxZoom;
    _viewportController.moveTo(
      CameraViewportState(
        center: _position(building.longitude, building.latitude),
        zoom: zoom,
        pitch: _pitch(area.pitch),
        bearing: campus.bearing ?? area.bearing,
      ),
      transition: EasingViewportTransition(
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  final ViewportController _viewportController = ViewportController();
  MapboxMap? _map;
  bool? _flatOverride;
  double _pitch(double fallback) {
    final configured = widget.campus?.pitch ?? fallback;
    if (_flatOverride == true) return 0;
    if (_flatOverride == false && configured == 0)
      return fallback > 0 ? fallback : 50;
    return configured;
  }

  Future<bool?> toggleDimension() async {
    final map = _map;
    final campusId = widget.campus?.id;
    if (map == null) return null;
    final camera = await map.getCameraState();
    if (!mounted || _map != map || campusId != widget.campus?.id) return null;
    _flatOverride = _flatOverride == null ? camera.pitch > 0 : !_flatOverride!;
    final area = widget.campus == null ? null : areaForCampus(widget.campus!);
    _viewportController.moveTo(
      CameraViewportState(
        center: camera.center,
        zoom: camera.zoom,
        pitch: _pitch(area?.pitch ?? 50),
        bearing: camera.bearing,
      ),
      transition: EasingViewportTransition(
        duration: const Duration(milliseconds: 350),
      ),
    );
    return !_flatOverride!;
  }

  GeoJsonSource? _editorSource;
  GeoJsonSource? _campusSource;
  GeoJsonSource? _buildingSource;
  GeoJsonSource? _routeSource;
  GeoJsonSource? _alternativeRouteSource;
  GeoJsonSource? _customBuildingSource;
  int _customBuildingRequest = 0;
  GeoJsonSource? _locationSource;
  GeoJsonSource? _structureSource;
  GeoJsonSource? _visualSource;
  int _visualRequest = 0;
  String? _visualKey;
  List<double>? _location;
  bool _styleReady = false;
  int _revision = 0;
  int _boundsRevision = 0;
  CampusCameraPolicy? _cameraPolicy;
  String? _policyCampusId;
  Future<void> _appearanceUpdate = Future<void>.value();

  Point _position(double longitude, double latitude) =>
      Point(coordinates: Position(longitude, latitude));

  int _buildingNumber(int index, Building building) {
    return campusBuildingNumber(building) ?? index + 1;
  }

  String _campusGeoJson() {
    final campus = widget.campus;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': campus == null
          ? []
          : [
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'Point',
                  'coordinates': [campus.longitude, campus.latitude],
                },
                'properties': {'campusId': campus.id},
              },
            ],
    });
  }

  String _buildingGeoJson() {
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (final entry in widget.buildings.asMap().entries)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [entry.value.longitude, entry.value.latitude],
            },
            'properties': {
              'buildingId': entry.value.id,
              'number': '${_buildingNumber(entry.key, entry.value)}',
              'routeOrigin': entry.value.id == widget.routeOriginBuildingId,
              'routeDestination':
                  entry.value.id == widget.routeDestinationBuildingId,
            },
          },
      ],
    });
  }

  String _routeGeoJson() {
    final coordinates = widget.routeCoordinates;
    final features = <Map<String, dynamic>>[];
    if (coordinates != null && coordinates.length >= 2) {
      features.add({
        'type': 'Feature',
        'properties': {'kind': 'route'},
        'geometry': {'type': 'LineString', 'coordinates': coordinates},
      });
      if (widget.routeOriginBuildingId == null) {
        features.add(_routeEndpoint('start', coordinates.first));
      }
      if (widget.routeDestinationBuildingId == null) {
        features.add(_routeEndpoint('end', coordinates.last));
      }
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  Map<String, dynamic> _routeEndpoint(String kind, List<double> coordinate) => {
    'type': 'Feature',
    'properties': {'kind': kind},
    'geometry': {'type': 'Point', 'coordinates': coordinate},
  };

  String _alternativeRoutesGeoJson() => jsonEncode({
    'type': 'FeatureCollection',
    'features': [
      for (final coordinates in widget.alternativeRouteCoordinates)
        if (coordinates.length >= 2)
          {
            'type': 'Feature',
            'properties': <String, dynamic>{},
            'geometry': {'type': 'LineString', 'coordinates': coordinates},
          },
    ],
  });

  String _structureGeoJson() => jsonEncode({
    'type': 'FeatureCollection',
    'features': [
      for (final s in widget.structures)
        {
          'type': 'Feature',
          'properties': {'id': s.id},
          'geometry': {
            'type': 'Point',
            'coordinates': [s.location.longitude, s.location.latitude],
          },
        },
    ],
  });

  void focusOnStructure(StructureLocationDto structure) {
    final campus = widget.campus;
    if (campus == null || _map == null) return;
    final area = areaForCampus(campus);
    _viewportController.moveTo(
      CameraViewportState(
        center: _position(
          structure.location.longitude,
          structure.location.latitude,
        ),
        zoom: 18.5.clamp(area.minZoom, area.maxZoom),
        pitch: _pitch(area.pitch),
        bearing: campus.bearing ?? area.bearing,
      ),
      transition: EasingViewportTransition(
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  String _locationGeoJson() => jsonEncode({
    'type': 'FeatureCollection',
    'features': _location == null
        ? []
        : [
            {
              'type': 'Feature',
              'properties': <String, dynamic>{},
              'geometry': {'type': 'Point', 'coordinates': _location},
            },
          ],
  });

  CoordinateBounds _worldBounds() => CoordinateBounds(
    southwest: _position(-180, -85),
    northeast: _position(180, 85),
    infiniteBounds: true,
  );

  Future<void> focusOnLocation(double latitude, double longitude) async {
    final map = _map;
    if (map == null) throw StateError('El mapa aún no está listo');
    final revision = ++_boundsRevision;
    final campus = widget.campus;
    final policy = campus == null ? null : await _policyFor(campus);
    bool current() =>
        mounted &&
        revision == _boundsRevision &&
        _map == map &&
        widget.campus?.id == campus?.id;
    if (!current()) return;
    final inside = policy?.contains(latitude, longitude) ?? false;
    _location = [longitude, latitude];
    await _locationSource?.updateGeoJSON(_locationGeoJson());
    if (!current()) return;
    await map.setBounds(
      CameraBoundsOptions(
        bounds: inside ? _boundsForPolicy(policy!) : _worldBounds(),
        minZoom: inside ? policy!.minZoom : 0,
        maxZoom: inside ? policy!.maxZoom : 22,
      ),
    );
    if (!current()) return;
    _viewportController.moveTo(
      CameraViewportState(
        center: _position(longitude, latitude),
        zoom: inside ? math.max(16, policy!.minZoom).toDouble() : 16,
        pitch: _pitch(policy?.area.pitch ?? 50),
        bearing: campus?.bearing ?? policy?.area.bearing ?? -20,
      ),
      transition: EasingViewportTransition(
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  /// Actualiza el marcador sin mover la cámara.
  Future<void> updateUserLocation(double latitude, double longitude) async {
    _location = [longitude, latitude];
    await _locationSource?.updateGeoJSON(_locationGeoJson());
  }

  Future<void> fitRoute(
    List<List<double>> coordinates, {
    bool includeLocation = false,
  }) async {
    final map = _map;
    if (map == null || coordinates.length < 2) return;
    final location = _location;
    final points = includeLocation && location != null
        ? [...coordinates, location]
        : coordinates;
    final revision = ++_boundsRevision, campus = widget.campus;
    bool current() =>
        mounted &&
        revision == _boundsRevision &&
        _map == map &&
        widget.campus?.id == campus?.id;
    try {
      final policy = campus == null ? null : await _policyFor(campus);
      if (!current()) return;
      final pitch = _pitch(policy?.area.pitch ?? 50),
          bearing = campus?.bearing ?? policy?.area.bearing ?? -20;
      final camera = await map.cameraForCoordinates(
        points.map((p) => _position(p[0], p[1])).toList(),
        MbxEdgeInsets(top: 220, left: 60, bottom: 180, right: 60),
        bearing,
        pitch,
      );
      if (!current()) return;
      final inside = policy?.containsRoute(points) ?? false;
      final rawZoom = camera.zoom;
      final zoom =
          inside && (rawZoom == null || !rawZoom.isFinite || rawZoom <= 0)
          ? policy!.initialZoom(campus!)
          : rawZoom ?? policy?.area.initialZoom ?? 16.5;
      await map.setBounds(
        CameraBoundsOptions(
          bounds: inside ? _boundsForPolicy(policy!) : _worldBounds(),
          minZoom: inside ? policy!.fitMinimum(zoom) : 0,
          maxZoom: inside ? policy!.maxZoom : 22,
          minPitch: 0,
          maxPitch: 85,
        ),
      );
      if (!current()) return;
      _viewportController.moveTo(
        CameraViewportState(
          center:
              inside && (rawZoom == null || !rawZoom.isFinite || rawZoom <= 0)
              ? _position(policy!.longitude, policy.latitude)
              : camera.center,
          zoom: zoom,
          pitch: pitch,
          bearing: bearing,
        ),
        transition: EasingViewportTransition(
          duration: const Duration(milliseconds: 850),
        ),
      );
    } catch (error) {
      debugPrint('[UCT Mapbox] No se pudo centrar la ruta: $error');
    }
  }

  @override
  void didUpdateWidget(covariant CampusMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.campus?.id != widget.campus?.id ||
        oldWidget.campus?.zoom != widget.campus?.zoom ||
        oldWidget.campus?.pitch != widget.campus?.pitch ||
        oldWidget.campus?.bearing != widget.campus?.bearing ||
        oldWidget.campus?.latitude != widget.campus?.latitude ||
        oldWidget.campus?.longitude != widget.campus?.longitude) {
      _flatOverride = null;
      _cameraPolicy = null;
      _policyCampusId = null;
      final campus = widget.campus;
      if (campus != null) {
        // Se aplica el nuevo límite antes de mover la cámara.
        fitToCampus(campus);
      }
    }
    if (oldWidget.campus?.id != widget.campus?.id && _styleReady) {
      _applyCampusAppearance();
    }
    _refreshSources();
  }

  Future<void> _applyCampusAppearance() {
    final map = _map;
    if (map == null || !_styleReady) return Future<void>.value();
    final revision = _revision;
    final campusId = widget.campus?.id;
    final illustrated = usesEnhancedCampusAppearance(widget.campus);
    final properties = mapAppearanceFor(widget.campus);
    bool current() =>
        mounted &&
        _styleReady &&
        revision == _revision &&
        campusId == widget.campus?.id;
    void unsupported(String property, Object error) => debugPrint(
      '[UCT Mapbox] Propiedad visual no disponible ($property): $error',
    );
    // Serializar evita que respuestas de un campus anterior sobrescriban al nuevo.
    _appearanceUpdate = _appearanceUpdate.then((_) async {
      await applyMapAppearance(
        properties: properties,
        setProperty: (key, value) =>
            map.setStyleImportConfigProperty('basemap', key, value),
        isCurrent: current,
        onUnsupported: unsupported,
      );
      await applyMapAppearance(
        properties: {
          'circle-color': illustrated ? '#2464DF' : '#FFFFFF',
          'circle-stroke-color': illustrated ? '#FFFFFF' : '#003865',
          'circle-radius': illustrated ? 15.0 : 19.0,
          'circle-stroke-width': illustrated ? 2.0 : 3.0,
        },
        setProperty: (key, value) =>
            map.setStyleLayerProperty(_buildingCircleLayerId, key, value),
        isCurrent: current,
        onUnsupported: unsupported,
      );
      await applyMapAppearance(
        properties: {
          'text-color': illustrated ? '#FFFFFF' : '#003865',
          'text-size': illustrated ? 14.0 : 16.0,
        },
        setProperty: (key, value) =>
            map.setStyleLayerProperty(_buildingTextLayerId, key, value),
        isCurrent: current,
        onUnsupported: unsupported,
      );
    });
    return _appearanceUpdate;
  }

  CoordinateBounds _boundsForPolicy(
    CampusCameraPolicy policy, {
    bool includeTarget = false,
  }) {
    final target = includeTarget ? widget.focusLocation : null;
    return CoordinateBounds(
      southwest: _position(
        target == null
            ? policy.west
            : math.min(policy.west, target.longitude - .0002),
        target == null
            ? policy.south
            : math.min(policy.south, target.latitude - .0002),
      ),
      northeast: _position(
        target == null
            ? policy.east
            : math.max(policy.east, target.longitude + .0002),
        target == null
            ? policy.north
            : math.max(policy.north, target.latitude + .0002),
      ),
      infiniteBounds: false,
    );
  }

  Future<CampusCameraPolicy> _policyFor(Campus campus) async {
    if (_policyCampusId == campus.id && _cameraPolicy != null)
      return _cameraPolicy!;
    final policy = await loadCampusCameraPolicy(campus);
    if (mounted && identical(widget.campus, campus)) {
      _policyCampusId = campus.id;
      _cameraPolicy = policy;
    }
    return policy;
  }

  Future<void> _applyBoundsAndMove(Campus campus) async {
    final map = _map;
    if (map == null) return;
    final revision = ++_boundsRevision;
    bool current() =>
        mounted &&
        revision == _boundsRevision &&
        _map == map &&
        widget.campus?.id == campus.id;
    try {
      final policy = await _policyFor(campus);
      if (!current()) return;
      await map.setBounds(
        CameraBoundsOptions(
          bounds: _boundsForPolicy(policy, includeTarget: true),
          minZoom: policy.minZoom,
          maxZoom: policy.maxZoom,
          minPitch: 0,
          maxPitch: 85,
        ),
      );
      if (!current()) return;
      _viewportController.moveTo(
        CameraViewportState(
          center: _position(policy.longitude, policy.latitude),
          zoom: policy.initialZoom(campus),
          pitch: _pitch(policy.area.pitch),
          bearing: campus.bearing ?? policy.area.bearing,
        ),
        transition: EasingViewportTransition(
          duration: const Duration(milliseconds: 850),
        ),
      );
    } catch (error) {
      debugPrint('[UCT Mapbox] No se pudieron aplicar límites: $error');
    }
  }

  /// Puede ser invocado por el botón "Centrar campus" del orquestador.
  void fitToCampus(Campus campus) {
    _applyBoundsAndMove(campus);
  }

  /// Restablece la cámara del campus en la vista inclinada.
  void restoreCampus3D(Campus campus) {
    _flatOverride = false;
    _applyBoundsAndMove(campus);
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    final campus = widget.campus;
    if (campus != null) await _applyBoundsAndMove(campus);
    if (mounted) widget.onReady?.call(this);
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    _styleReady = false;
    _visualRequest++;
    final revision = ++_revision;
    try {
      final campusSource = GeoJsonSource(
        id: _campusSourceId,
        data: _campusGeoJson(),
      );
      final buildingSource = GeoJsonSource(
        id: _buildingSourceId,
        data: _buildingGeoJson(),
      );
      final routeSource = GeoJsonSource(
        id: _routeSourceId,
        data: _routeGeoJson(),
      );
      final alternativeRouteSource = GeoJsonSource(
        id: _alternativeRouteSourceId,
        data: _alternativeRoutesGeoJson(),
      );
      final customBuildingSource = GeoJsonSource(
        id: _customBuildingSourceId,
        data: '{"type":"FeatureCollection","features":[]}',
      );
      final locationSource = GeoJsonSource(
        id: _locationSourceId,
        data: _locationGeoJson(),
      );
      final structureSource = GeoJsonSource(
        id: _structureSourceId,
        data: _structureGeoJson(),
      );
      final visualSource = GeoJsonSource(
        id: _visualSourceId,
        data: CampusVisualRepository.empty,
      );
      await map.addSource(visualSource);
      await map.addSource(campusSource);
      await map.addSource(buildingSource);
      await map.addSource(routeSource);
      await map.addSource(alternativeRouteSource);
      await map.addSource(customBuildingSource);
      await map.addSource(locationSource);
      await map.addSource(structureSource);

      // Solo áreas verificadas; no genera vegetación o edificios aproximados.
      await map.addLayer(
        FillLayer(
          id: 'uct-campus-landscape-fill',
          sourceId: _visualSourceId,
          slot: 'bottom',
          filter: [
            'in',
            ['get', 'kind'],
            [
              'literal',
              ['grass', 'garden', 'wood', 'paving', 'parking'],
            ],
          ],
          fillColorExpression: [
            'match',
            ['get', 'kind'],
            'grass',
            '#68B34E',
            'garden',
            '#91C968',
            'wood',
            '#3E7A48',
            'paving',
            '#D7D8D2',
            'parking',
            '#AEB3B0',
            '#E8EBD7',
          ],
          fillOpacity: 0.96,
        ),
      );
      await map.addLayer(
        LineLayer(
          id: 'uct-campus-landscape-outline',
          sourceId: _visualSourceId,
          slot: 'bottom',
          filter: [
            'in',
            ['get', 'kind'],
            [
              'literal',
              ['grass', 'garden', 'wood', 'paving', 'parking'],
            ],
          ],
          lineColorExpression: [
            'match',
            ['get', 'kind'],
            'paving',
            '#A7ADA9',
            'parking',
            '#8E9692',
            '#4E8A4A',
          ],
          lineWidth: 1,
          lineOpacity: 0.78,
        ),
      );
      // Limita el recorte al mapa base y a las superficies deportivas OSM.
      // No elimina nuestros modelos ni los edificios fuera de las canchas.
      try {
        await map.addLayer(
          ClipLayer(
            id: 'uct-sports-court-basemap-clip',
            sourceId: _visualSourceId,
            filter: [
              '==',
              ['get', 'kind'],
              'sportsCourt',
            ],
            clipLayerScope: ['basemap'],
            clipLayerTypes: ['model'],
          ),
        );
      } catch (error) {
        debugPrint('[UCT Mapbox] Recorte de canchas no disponible: $error');
      }
      try {
        await map.addLayer(
          ClipLayer(
            id: 'uct-complex-buildings-basemap-clip',
            sourceId: _visualSourceId,
            filter: [
              'all',
              [
                '==',
                ['get', 'kind'],
                'illustrativeBuilding',
              ],
              [
                '==',
                ['get', 'replaceBasemap'],
                true,
              ],
            ],
            clipLayerScope: ['basemap'],
            clipLayerTypes: ['model'],
          ),
        );
      } catch (error) {
        debugPrint('[UCT Mapbox] Recorte del complejo no disponible: $error');
      }
      await map.addLayer(
        FillLayer(
          id: 'uct-sports-court-fill',
          sourceId: _visualSourceId,
          slot: 'top',
          filter: [
            '==',
            ['get', 'kind'],
            'sportsCourt',
          ],
          fillColorExpression: [
            'match',
            ['get', 'sport'],
            'basketball',
            '#C77868',
            'tennis',
            '#62A6AB',
            'soccer',
            '#71B157',
            '#71B157',
          ],
          fillOutlineColor: 0xFF386F78,
        ),
      );
      await map.addLayer(
        LineLayer(
          id: 'uct-sports-court-outline',
          sourceId: _visualSourceId,
          slot: 'top',
          filter: [
            '==',
            ['get', 'kind'],
            'sportsCourt',
          ],
          lineColor: 0xFF386F78,
          lineWidth: 2,
        ),
      );
      await map.addLayer(
        LineLayer(
          id: 'uct-sports-court-markings',
          sourceId: _visualSourceId,
          slot: 'top',
          filter: [
            '==',
            ['get', 'kind'],
            'courtMarking',
          ],
          lineColor: 0xFFFFFFFF,
          lineWidth: 1.2,
          lineOpacity: 0.95,
        ),
      );
      // Volumen decorativo solicitado por el usuario; no es una huella verificada.
      await map.addLayer(
        FillLayer(
          id: 'uct-illustrative-building-plan',
          sourceId: _visualSourceId,
          slot: 'bottom',
          filter: [
            'all',
            [
              '==',
              ['get', 'kind'],
              'illustrativeBuilding',
            ],
            [
              '==',
              ['get', 'part'],
              'body',
            ],
          ],
          fillColorExpression: [
            'match',
            ['get', 'finish'],
            'rukaWall',
            '#B98656',
            '#FFFFFF',
          ],
          fillOutlineColor: 0xFFD3D6D8,
        ),
      );
      await map.addLayer(
        FillExtrusionLayer(
          id: 'uct-illustrative-building-volume',
          sourceId: _visualSourceId,
          slot: 'middle',
          filter: [
            '==',
            ['get', 'kind'],
            'illustrativeBuilding',
          ],
          fillExtrusionColorExpression: [
            'match',
            ['get', 'finish'],
            'rukaWall',
            '#B98656',
            'rukaRoof',
            '#9B6A3E',
            'roofMetal',
            '#E7EAE6',
            'window',
            '#A3B5BC',
            'yellowFacade',
            '#E7D978',
            '#FFFFFF',
          ],
          fillExtrusionHeightExpression: ['get', 'heightMeters'],
          fillExtrusionBaseExpression: ['get', 'baseMeters'],
          fillExtrusionVerticalGradient: true,
          fillExtrusionCastShadows: true,
        ),
      );
      await map.addLayer(
        FillLayer(
          id: 'uct-verified-building-footprints-fill',
          sourceId: _customBuildingSourceId,
          slot: 'bottom',
          fillColor: 0xFFF5F4EF,
          fillOpacity: 0.9,
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: _structureLayerId,
          sourceId: _structureSourceId,
          circleRadius: 10,
          circleColor: _yellow,
          circleStrokeColor: _blue,
          circleStrokeWidth: 2,
        ),
      );
      if (widget.onEditorMapTap == null)
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: _structureLayerId), (
            feature,
            context,
          ) {
            final id = feature.properties['id']?.toString();
            for (final structure in widget.structures) {
              if (structure.id == id) {
                widget.onStructureTap(structure);
                break;
              }
            }
          }),
          interactionID: 'uct-structure-tap',
        );

      await map.addLayer(
        CircleLayer(
          id: 'uct-location-dot',
          sourceId: _locationSourceId,
          circleRadius: 8,
          circleColor: 0xFF1684F8,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 3,
        ),
      );

      await map.addLayer(
        LineLayer(
          id: 'uct-route-alternatives-line',
          sourceId: _alternativeRouteSourceId,
          lineColor: _blue,
          lineWidth: 4,
          lineOpacity: 0.4,
          lineDasharray: [2, 2],
        ),
      );
      await map.addLayer(
        LineLayer(
          id: 'uct-route-line',
          sourceId: _routeSourceId,
          lineColor: _blue,
          lineWidth: 6,
          lineOpacity: 0.9,
          lineDasharray: [2, 2],
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: 'uct-route-endpoints',
          sourceId: _routeSourceId,
          filter: [
            'in',
            ['get', 'kind'],
            [
              'literal',
              ['start', 'end'],
            ],
          ],
          circleRadius: 8,
          circleColorExpression: [
            'match',
            ['get', 'kind'],
            'start',
            '#EAA221',
            '#1684F8',
          ],
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 2.5,
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: _campusLayerId,
          sourceId: _campusSourceId,
          circleRadius: 22,
          circleColor: _blue,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 3,
        ),
      );
      var campusLogoLoaded = false;
      try {
        final logo = await rootBundle.load('assets/images/logo_uct.png');
        if (!mounted || revision != _revision) return;
        await map.addImage(
          _campusLogoId,
          1.0,
          StyleImage.bytes(
            logo.buffer.asUint8List(logo.offsetInBytes, logo.lengthInBytes),
          ),
        );
        campusLogoLoaded = true;
      } catch (error) {
        debugPrint('[UCT Mapbox] No se pudo cargar el logo del campus: $error');
      }
      if (!mounted || revision != _revision) return;
      await map.addLayer(
        SymbolLayer(
          id: _campusTextLayerId,
          sourceId: _campusSourceId,
          iconImage: campusLogoLoaded ? _campusLogoId : null,
          iconSize: 0.16,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          // Fallback legible si el dispositivo no puede registrar la imagen.
          textField: campusLogoLoaded ? null : 'UCT',
          textColor: 0xFFFFFFFF,
          textSize: 14,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: 'uct-building-route-highlight',
          sourceId: _buildingSourceId,
          filter: [
            'any',
            [
              '==',
              ['get', 'routeOrigin'],
              true,
            ],
            [
              '==',
              ['get', 'routeDestination'],
              true,
            ],
          ],
          circleRadius: 24,
          // El círculo base se dibuja encima; este relleno blanco solo amplía
          // su borde y permite que el anillo de color quede visible.
          circleColor: 0xFFFFFFFF,
          circleStrokeColorExpression: [
            'case',
            [
              '==',
              ['get', 'routeOrigin'],
              true,
            ],
            '#EAA221',
            '#1684F8',
          ],
          circleStrokeWidth: 4,
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: _buildingCircleLayerId,
          sourceId: _buildingSourceId,
          circleRadius: 19,
          circleColor: 0xFFFFFFFF,
          circleStrokeColor: _blue,
          circleStrokeWidth: 3,
        ),
      );
      await map.addLayer(
        SymbolLayer(
          id: _buildingTextLayerId,
          sourceId: _buildingSourceId,
          textFieldExpression: ['get', 'number'],
          textColor: _blue,
          textSize: 16,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
      );

      await map.addLayer(
        CircleLayer(
          id: _referenceCircleId,
          sourceId: _visualSourceId,
          filter: [
            'all',
            [
              '==',
              ['get', 'kind'],
              'buildingReference',
            ],
            [
              '!=',
              ['get', 'number'],
              14,
            ],
          ],
          circleRadius: 15,
          circleColor: 0xFF2464DF,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 2,
        ),
      );
      await map.addLayer(
        SymbolLayer(
          id: _referenceTextId,
          sourceId: _visualSourceId,
          filter: [
            'all',
            [
              '==',
              ['get', 'kind'],
              'buildingReference',
            ],
            [
              '!=',
              ['get', 'number'],
              14,
            ],
          ],
          textFieldExpression: [
            'to-string',
            ['get', 'number'],
          ],
          textColor: 0xFFFFFFFF,
          textSize: 14,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
      );
      await map.addLayer(
        CircleLayer(
          id: _rukaCircleId,
          sourceId: _visualSourceId,
          filter: [
            'all',
            [
              '==',
              ['get', 'kind'],
              'buildingReference',
            ],
            [
              '==',
              ['get', 'number'],
              14,
            ],
          ],
          circleRadius: 15,
          circleColor: 0xFF2464DF,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 2,
          circleTranslate: [0, -40],
          circleTranslateAnchor: CircleTranslateAnchor.VIEWPORT,
        ),
      );
      await map.addLayer(
        SymbolLayer(
          id: _rukaTextId,
          sourceId: _visualSourceId,
          filter: [
            'all',
            [
              '==',
              ['get', 'kind'],
              'buildingReference',
            ],
            [
              '==',
              ['get', 'number'],
              14,
            ],
          ],
          textField: '14',
          textColor: 0xFFFFFFFF,
          textSize: 14,
          textTranslate: [0, -40],
          textTranslateAnchor: TextTranslateAnchor.VIEWPORT,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
      );
      for (final layer in [
        _referenceCircleId,
        _referenceTextId,
        _rukaCircleId,
        _rukaTextId,
      ]) {
        if (widget.onEditorMapTap == null)
          map.addInteraction(
            TapInteraction(FeaturesetDescriptor(layerId: layer), (feature, _) {
              if (!mounted) return;
              showModalBottomSheet<void>(
                context: context,
                builder: (_) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          feature.properties['name']?.toString() ??
                              'Referencia del campus',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Ubicación de referencia del plano del campus. '
                          'Su ficha administrativa y la navegación aún no están disponibles.'
                          '${feature.properties['illustrative'] == true ? ' El volumen dibujado es ilustrativo; su forma y altura son aproximadas.' : ''}',
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            interactionID: 'uct-reference-tap-$layer',
          );
      }

      if (widget.onEditorMapTap == null)
        map.addInteraction(
          TapInteraction(
            FeaturesetDescriptor(layerId: _buildingCircleLayerId),
            (feature, context) {
              final id = feature.properties['buildingId']?.toString();
              if (id == null) return;
              final index = widget.buildings.indexWhere((b) => b.id == id);
              if (index == -1) return;
              final building = widget.buildings[index];
              widget.onBuildingTap(_buildingNumber(index, building), building);
            },
          ),
          interactionID: 'uct-building-tap',
        );
      // El numero se dibuja encima del circulo; ambas capas son pulsables.
      if (widget.onEditorMapTap == null)
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: _buildingTextLayerId), (
            feature,
            context,
          ) {
            final id = feature.properties['buildingId']?.toString();
            if (id == null) return;
            final index = widget.buildings.indexWhere((b) => b.id == id);
            if (index == -1) return;
            final building = widget.buildings[index];
            widget.onBuildingTap(_buildingNumber(index, building), building);
          }),
          interactionID: 'uct-building-label-tap',
        );
      if (widget.onEditorMapTap == null)
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: _campusLayerId), (
            feature,
            context,
          ) {
            final campus = widget.campus;
            if (campus != null) widget.onCampusTap(campus);
          }),
          interactionID: 'uct-campus-tap',
        );
      if (widget.onEditorMapTap == null)
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: _campusTextLayerId), (
            feature,
            context,
          ) {
            final campus = widget.campus;
            if (campus != null) widget.onCampusTap(campus);
          }),
          interactionID: 'uct-campus-label-tap',
        );

      if (!mounted || revision != _revision) return;
      _campusSource = campusSource;
      _buildingSource = buildingSource;
      _routeSource = routeSource;
      _alternativeRouteSource = alternativeRouteSource;
      _customBuildingSource = customBuildingSource;
      _locationSource = locationSource;
      _structureSource = structureSource;
      _visualSource = visualSource;
      _visualKey = null;
      if (widget.editorGeoJson != null) {
        final source = GeoJsonSource(
          id: 'uct-editor',
          data: widget.editorGeoJson!,
        );
        await map.addSource(source);
        _editorSource = source;
        await map.addLayer(
          LineLayer(
            id: 'uct-editor-boundary',
            sourceId: 'uct-editor',
            filter: [
              '==',
              ['get', 'kind'],
              'boundary',
            ],
            lineColor: 0xFF4B6D38,
            lineWidth: 2,
            lineDasharray: [3, 3],
          ),
        );
        await map.addLayer(
          LineLayer(
            id: 'uct-editor-edges',
            sourceId: 'uct-editor',
            filter: [
              '==',
              ['get', 'kind'],
              'edge',
            ],
            lineColorExpression: [
              'case',
              ['get', 'selected'],
              '#EAA221',
              ['get', 'enabled'],
              '#003865',
              '#999999',
            ],
            lineWidth: 5,
          ),
        );
        await map.addLayer(
          CircleLayer(
            id: 'uct-editor-nodes',
            sourceId: 'uct-editor',
            filter: [
              '==',
              ['get', 'kind'],
              'node',
            ],
            circleRadius: 9,
            circleColorExpression: [
              'match',
              ['get', 'type'],
              'buildingEntrance',
              '#DF7618',
              'room',
              '#8A42AC',
              'staircase',
              '#CF4454',
              'elevator',
              '#078B9A',
              'ramp',
              '#2A8C55',
              '#2865CC',
            ],
            circleStrokeColorExpression: [
              'case',
              ['get', 'selected'],
              '#EAA221',
              '#FFFFFF',
            ],
            circleStrokeWidth: 3,
          ),
        );
        await map.addLayer(
          SymbolLayer(
            id: 'uct-editor-names',
            sourceId: 'uct-editor',
            filter: [
              '==',
              ['get', 'kind'],
              'node',
            ],
            textFieldExpression: ['get', 'name'],
            textSize: 12,
            textColor: 0xFF003865,
            textHaloColor: 0xFFFFFFFF,
            textHaloWidth: 1,
            textOffset: [0, 1.5],
          ),
        );
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: 'uct-editor-nodes'), (
            feature,
            _,
          ) {
            final id = feature.properties['id']?.toString();
            if (id != null) widget.onEditorNodeTap?.call(id);
          }),
          interactionID: 'editor-node',
        );
        map.addInteraction(
          TapInteraction(FeaturesetDescriptor(layerId: 'uct-editor-edges'), (
            feature,
            context,
          ) {
            final id = feature.properties['id']?.toString();
            final p = context.point.coordinates;
            if (id != null && id != 'pending')
              widget.onEditorEdgeTap?.call(
                id,
                CampusCoordinateDto(
                  latitude: p.lat.toDouble(),
                  longitude: p.lng.toDouble(),
                ),
              );
          }),
          interactionID: 'editor-edge',
        );
        map.addInteraction(
          TapInteraction.onMap((context) {
            final position = context.point.coordinates;
            widget.onEditorMapTap?.call(
              CampusCoordinateDto(
                latitude: position.lat.toDouble(),
                longitude: position.lng.toDouble(),
              ),
            );
          }),
          interactionID: 'editor-map',
        );
      }
      _styleReady = true;
      await _applyCampusAppearance();
      await _refreshSources();
    } catch (error) {
      debugPrint('[UCT Mapbox] No se pudieron crear marcadores: $error');
    }
  }

  Future<void> _refreshSources() async {
    if (!_styleReady) return;
    try {
      if (widget.editorGeoJson != null)
        await _editorSource?.updateGeoJSON(widget.editorGeoJson!);
      await _campusSource?.updateGeoJSON(_campusGeoJson());
      await _buildingSource?.updateGeoJSON(_buildingGeoJson());
      await _routeSource?.updateGeoJSON(_routeGeoJson());
      await _alternativeRouteSource?.updateGeoJSON(_alternativeRoutesGeoJson());
      await _refreshCustomBuildings();
      await _refreshVisuals();
      await _locationSource?.updateGeoJSON(_locationGeoJson());
      await _structureSource?.updateGeoJSON(_structureGeoJson());
    } catch (error) {
      debugPrint('[UCT Mapbox] Error actualizando marcadores: $error');
    }
  }

  Future<void> _refreshVisuals() async {
    final campus = widget.campus;
    final occupied = <List<double>>[
      for (final b in widget.buildings) [b.longitude, b.latitude],
      for (final s in widget.structures)
        [s.location.longitude, s.location.latitude],
    ];
    final key = jsonEncode([
      campus?.id,
      occupied,
      widget.buildings.map(campusBuildingNumber).toList(),
    ]);
    if (_visualKey == key) return;
    _visualKey = key;
    final request = ++_visualRequest;
    try {
      await _visualSource?.updateGeoJSON(CampusVisualRepository.empty);
      if (campus == null) return;
      final repository = const CampusVisualRepository();
      final data = await repository.load(
        campus.id,
        occupiedLocations: occupied,
        preserveIllustrativeBuildings: true,
        occupiedReferenceNumbers: widget.buildings
            .map(campusBuildingNumber)
            .whereType<int>()
            .toSet(),
      );
      if (!mounted ||
          request != _visualRequest ||
          widget.campus?.id != campus.id)
        return;
      await _visualSource?.updateGeoJSON(data);
    } catch (error) {
      if (!mounted || request != _visualRequest) return;
      _visualKey = null;
      debugPrint('[UCT Mapbox] Datos visuales no disponibles: $error');
    }
  }

  Future<void> _refreshCustomBuildings() async {
    final request = ++_customBuildingRequest;
    final campus = widget.campus;
    await _customBuildingSource?.updateGeoJSON(
      '{"type":"FeatureCollection","features":[]}',
    );
    if (campus == null || !mounted || request != _customBuildingRequest) return;
    try {
      final data = await const CampusBuildingFootprints().load(
        campus.id,
        widget.buildings.map((building) => building.id).toSet(),
      );
      if (!mounted ||
          request != _customBuildingRequest ||
          widget.campus?.id != campus.id)
        return;
      await _customBuildingSource?.updateGeoJSON(data);
    } catch (error) {
      if (!mounted || request != _customBuildingRequest) return;
      await _customBuildingSource?.updateGeoJSON(
        '{"type":"FeatureCollection","features":[]}',
      );
      debugPrint(
        '[UCT Mapbox] Edificios personalizados no disponibles: $error',
      );
    }
  }

  @override
  void dispose() {
    _revision++;
    _customBuildingRequest++;
    _visualRequest++;
    _boundsRevision++;
    _viewportController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final campus = widget.campus;
    final area = campus == null ? null : areaForCampus(campus);
    final policy = campus == null
        ? null
        : (_policyCampusId == campus.id ? _cameraPolicy : null) ??
              CampusCameraPolicy.forCampus(campus);
    return MapWidget(
      styleUri: MapboxStyles.STANDARD,
      viewportController: _viewportController,
      viewport: CameraViewportState(
        center: campus == null
            ? _position(-72.5904, -38.7359)
            : _position(policy!.longitude, policy.latitude),
        zoom: campus == null ? 16.5 : policy!.initialZoom(campus),
        pitch: _pitch(area?.pitch ?? 50),
        bearing: widget.campus?.bearing ?? area?.bearing ?? -20,
      ),
      onMapCreated: _onMapCreated,
      onStyleLoadedListener: (_) => _onStyleLoaded(),
    );
  }
}
