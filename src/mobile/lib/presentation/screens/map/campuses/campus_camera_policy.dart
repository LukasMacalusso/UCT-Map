import 'dart:math' as math;

import '../../../../data/services/navigation_survey.dart';
import '../../../../domain/entities/campus.dart';
import 'campus_area_registry.dart';
import 'campus_map_area.dart';

/// Solo encuadre de pantalla: nunca altera el perímetro ni datos de navegación.
class CampusCameraPolicy {
  const CampusCameraPolicy._(
    this.area,
    this.west,
    this.south,
    this.east,
    this.north,
  );
  final CampusMapArea area;
  final double west, south, east, north;
  double get longitude => (west + east) / 2;
  double get latitude => (south + north) / 2;
  double get minZoom => area.minZoom;
  double get maxZoom => area.maxZoom;
  List<List<double>> get corners => [
    [west, south],
    [east, south],
    [east, north],
    [west, north],
  ];
  bool contains(double latitude, double longitude) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= south &&
      latitude <= north &&
      longitude >= west &&
      longitude <= east;
  bool containsRoute(List<List<double>> route) =>
      route.isNotEmpty &&
      route.every((p) => p.length == 2 && contains(p[1], p[0]));
  double initialZoom(Campus campus) {
    final value = campus.zoom;
    return value != null &&
            value.isFinite &&
            value >= minZoom &&
            value <= maxZoom
        ? value
        : area.initialZoom;
  }

  double fitMinimum(double fittedZoom) =>
      (fittedZoom - .25).clamp(0.0, maxZoom).toDouble();
  factory CampusCameraPolicy.forCampus(
    Campus campus, {
    List<List<double>> boundary = const [],
  }) {
    final area = areaForCampus(campus);
    if (boundary.isEmpty)
      return CampusCameraPolicy._(
        area,
        campus.longitude - area.longitudeSpan / 2,
        campus.latitude - area.latitudeSpan / 2,
        campus.longitude + area.longitudeSpan / 2,
        campus.latitude + area.latitudeSpan / 2,
      );
    final west = boundary.map((p) => p[0]).reduce(math.min),
        east = boundary.map((p) => p[0]).reduce(math.max);
    final south = boundary.map((p) => p[1]).reduce(math.min),
        north = boundary.map((p) => p[1]).reduce(math.max);
    // Margen geográfico de cámara de 30 m, no una extensión del recinto real.
    const latMargin = 30 / 111195;
    final lonMargin =
        30 / (111195 * math.cos((south + north) / 2 * math.pi / 180));
    return CampusCameraPolicy._(
      area,
      west - lonMargin,
      south - latMargin,
      east + lonMargin,
      north + latMargin,
    );
  }
}

Future<CampusCameraPolicy> loadCampusCameraPolicy(Campus campus) async {
  final survey = await NavigationSurvey.load(campus.id);
  return CampusCameraPolicy.forCampus(campus, boundary: survey.boundary);
}
