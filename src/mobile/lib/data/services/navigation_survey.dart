import '../../application/navigation/campus_geometry.dart';

import 'dart:convert';

import 'package:flutter/services.dart';

class NavigationSurvey {
  const NavigationSurvey(this.boundary, this.water);
  final List<List<double>> boundary;
  final List<List<List<double>>> water;
  bool contains(double latitude, double longitude) =>
      boundary.isNotEmpty && pointInPolygon([longitude, latitude], boundary);
  static final _cache = <String, NavigationSurvey>{};
  static Future<NavigationSurvey> load(String campusId) async {
    final cached = _cache[campusId];
    if (cached != null) return cached;
    if (campusId != '855f802e-311d-418e-b1a3-80cc2c360625')
      return const NavigationSurvey([], []);
    final raw = jsonDecode(
      await rootBundle.loadString(
        'assets/navigation/campuses/juan_pablo_ii_survey.json',
      ),
    ) as Map<String, dynamic>;
    List<List<double>> ring(dynamic value) => (value as List)
        .map((p) => (p as List).map((v) => (v as num).toDouble()).toList())
        .toList();
    final survey = NavigationSurvey(
      List.unmodifiable(
        ring(raw['boundary']).map((p) => List<double>.unmodifiable(p)),
      ),
      List.unmodifiable(
        (raw['water'] as List).map(
          (value) => List<List<double>>.unmodifiable(
            ring(value).map((p) => List<double>.unmodifiable(p)),
          ),
        ),
      ),
    );
    _cache[campusId] = survey;
    return survey;
  }
}
