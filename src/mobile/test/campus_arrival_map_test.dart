import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/navigation/campus_navigation.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/data/services/campus_graph_repository.dart';
import 'package:uct_map/data/services/local_navigation_graph_store.dart';
import 'package:uct_map/data/services/walking_directions.dart';
import 'package:uct_map/data/services/navigation_survey.dart';
import 'package:uct_map/presentation/screens/map/map_screen.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_map_view.dart';

import 'campus_arrival_planner_test.dart' show network;
import 'navigation_graph_editor_widget_test.dart' show login;

class _Directions extends WalkingDirections {
  int calls = 0;
  bool fail = false;
  @override
  Future<WalkingRoute> routeBetweenCoordinates(
    double lat,
    double lon,
    double toLat,
    double toLon,
  ) async {
    calls++;
    if (fail)
      throw const DirectionsException('Proveedor exterior sin conexión');
    return WalkingRoute(
      [
        [lon, lat],
        [toLon, toLat],
      ],
      1000,
      toLon == .001 ? 10 : 30,
    );
  }
}

Position position(double lat, double lon, {double accuracy = 5}) => Position(
  latitude: lat,
  longitude: lon,
  timestamp: DateTime.now(),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);
void main() {
  for (final fail in [false, true]) {
    testWidgets(
      fail ? 'fuera del campus no depende del proveedor exterior' : 'fuera del campus comienza en entrada, transición GPS y cancelación',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1000, 1200));
        const campus = '855f802e-311d-418e-b1a3-80cc2c360625';
        final data = CampusNavigationData.decode(
          network().encode().replaceAll('"c"', '"$campus"'),
        );
        final raw = jsonDecode(data.encode()) as Map<String, dynamic>;
        raw['verifiedByUser'] = true;
        final store = LocalNavigationGraphStore(
          readValue: (key) async =>
              key.contains('_active_') ? jsonEncode(raw) : null,
        );
        final directions = _Directions()..fail = fail;
        final stream = StreamController<Position>.broadcast();
        CampusMapView? map;
        final session = await login('Student');
        ApiClientProvider.reset(
          session: session,
          mockClient: MockClient((request) async {
            if (request.url.path == '/api/campus/campuses')
              return http.Response(
                jsonEncode([
                  {
                    'id': campus,
                    'name': 'San Juan Pablo II',
                    'latitude': -38.702,
                    'longitude': -72.547,
                  },
                ]),
                200,
              );
            if (request.url.path == '/api/campus/buildings')
              return http.Response(
                jsonEncode([
                  {
                    'id': 'building',
                    'campusId': campus,
                    'name': 'Destino de prueba',
                    'latitude': 0.0,
                    'longitude': .0021,
                    'floorsCount': 1,
                    'categoryId': 'cat',
                  },
                ]),
                200,
              );
            return http.Response('[]', 200);
          }),
        );
        await tester.runAsync(() => NavigationSurvey.load(campus));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapScreen(
                directions: directions,
                graphRepository: CampusGraphRepository(localStore: store),
                positionProvider: () async =>
                    position(-.01, 0, accuracy: fail ? 500 : 5),
                positionStreamProvider: () => stream.stream,
                mapBuilder: (value) {
                  map = value;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(map!.buildings, hasLength(1));
        map!.onBuildingTap(1, map!.buildings.single);
        await tester.pumpAndSettle();
        await tester.tap(find.text('CÓMO LLEGAR'));
        await tester.pumpAndSettle();
        expect(directions.calls, 0);
        expect(map!.routeCoordinates!.first, [.001, 0.0]);
        expect(map!.routeCoordinates!.last, [.0021, 0.0]);
        expect(map!.routeCoordinates, isNot(contains([0.0, -.01])));
        expect(
          find.textContaining('no incluye el trayecto desde tu ubicación'),
          findsOneWidget,
        );
        expect(find.text('Comparando alternativas…'), findsNothing);
        stream.add(position(-.01, 0));
        await tester.pumpAndSettle();
        expect(directions.calls, 0);
        stream.add(position(0, .001));
        await tester.pumpAndSettle();
        expect(find.text('Confirmar acceso al camino'), findsOneWidget);
        await tester.tap(find.text('Sí'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Estás fuera del campus.'), findsNothing);
        expect(map!.routeCoordinates!.last, [.0021, 0.0]);
        expect(directions.calls, 0);
        await tester.tap(find.text('Cancelar ruta'));
        await tester.pumpAndSettle();
        expect(map!.routeCoordinates, isNull);
        expect(map!.alternativeRouteCoordinates, isEmpty);
        await tester.pumpWidget(const SizedBox());
        await stream.close();
        directions.dispose();
        await session.signOut();
        session.dispose();
        ApiClientProvider.reset();
        await tester.binding.setSurfaceSize(null);
      },
    );
  }
}
