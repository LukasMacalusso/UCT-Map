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
  static const _surveyAssetByCampusId = {
    '855f802e-311d-418e-b1a3-80cc2c360625':
        'assets/navigation/campuses/juan_pablo_ii_survey.json',
    '8a82ec4c-a4b0-45e1-bfd9-c0e5adc5beea':
        'assets/navigation/campuses/san_francisco_survey.json',
  };

  static Future<NavigationSurvey> load(String campusId) async {
    final cached = _cache[campusId];
    if (cached != null) return cached;
    final asset = _surveyAssetByCampusId[campusId];
    if (asset == null) return const NavigationSurvey([], []);
    final raw =
        jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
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
