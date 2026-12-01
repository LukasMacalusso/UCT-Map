import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/data/services/campus_graph_repository.dart';
import 'package:uct_map/data/services/local_navigation_graph_store.dart';
import 'package:uct_map/data/services/navigation_survey.dart';
import 'package:uct_map/data/services/walking_directions.dart';
import 'package:uct_map/presentation/screens/map/map_screen.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_map_view.dart';

import 'campus_arrival_map_test.dart' show position;
import 'campus_arrival_planner_test.dart' show network;
import 'navigation_graph_editor_widget_test.dart' show login;

class DelayedDirections extends WalkingDirections {
  final pending = <double, Completer<WalkingRoute>>{};
  @override
  Future<WalkingRoute> routeBetweenCoordinates(
    double lat,
    double lon,
    double toLat,
    double toLon,
  ) => (pending[toLon] = Completer<WalkingRoute>()).future;
  void complete(double lon, double seconds) => pending[lon]!.complete(
    WalkingRoute(
      [
        [0, -.01],
        [lon, 0],
      ],
      1000,
      seconds,
    ),
  );
}

void main() {
  for (final mode in ['normal', 'manual', 'timeout', 'unavailable']) {
    testWidgets('origen exterior sin esperas: $mode', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      const campus = '855f802e-311d-418e-b1a3-80cc2c360625';
      final raw = jsonDecode(
        network().encode().replaceAll('"c"', '"$campus"'),
      ) as Map<String, dynamic>;
      (raw['nodes'] as List).add({
        'id': 'gate-c',
        'campusId': campus,
        'type': 'campusEntrance',
        'latitude': 0,
        'longitude': .003,
      });
      (raw['edges'] as List).add({
        'from': 'gate-c',
        'to': 'door',
        'costMeters': 101,
        'accessible': true,
      });
      raw['verifiedByUser'] = true;
      var graphReads = 0, gpsReads = 0;
      final store = LocalNavigationGraphStore(
        readValue: (key) async {
          if (key.contains('_active_')) {
            graphReads++;
            return jsonEncode(raw);
          }
          return null;
        },
      );
      final directions = DelayedDirections();
      final gps = Completer<Position>();
      CampusMapView? map;
      final session = await login('Student');
      ApiClientProvider.reset(
        session: session,
        mockClient: MockClient((r) async {
          if (r.url.path.endsWith('/campuses'))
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
          if (r.url.path.endsWith('/buildings'))
            return http.Response(
              jsonEncode([
                {
                  'id': 'building',
                  'campusId': campus,
                  'name': 'Destino',
                  'latitude': 0,
                  'longitude': .0021,
                  'floorsCount': 1,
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
              positionProvider: () async {
                gpsReads++;
                if (mode == 'unavailable')
                  throw const DirectionsException('GPS no disponible');
                if (mode != 'normal') return gps.future;
                return position(-.01, 0);
              },
              positionStreamProvider: () => const Stream.empty(),
              mapBuilder: (value) {
                map = value;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> request() async {
        map!.onBuildingTap(1, map!.buildings.single);
        await tester.pumpAndSettle();
        await tester.tap(find.text('CÓMO LLEGAR'));
        // El spinner permanece mientras las respuestas controladas están pendientes.
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      if (mode == 'normal') {
        await request();
        await tester.pumpAndSettle();
        expect(directions.pending, isEmpty);
        expect(map!.routeCoordinates!.first, [.001, 0.0]);
        expect(find.text('Comparando alternativas…'), findsNothing);
        await tester.tap(find.text('Cancelar ruta'));
        await tester.pumpAndSettle();
        await request();
        await tester.pumpAndSettle();
        expect(gpsReads, 1);
        expect(graphReads, 1);
        expect(directions.pending, isEmpty);
        await tester.tap(find.text('Cancelar ruta'));
        await tester.pumpAndSettle();
        expect(map!.routeCoordinates, isNull);
      } else {
        await request();
        if (mode != 'unavailable')
          expect(find.text('Obteniendo ubicación…'), findsOneWidget);
        if (mode == 'manual') {
          await tester.tap(find.text('Elegir entrada sin GPS'));
          await tester.pumpAndSettle();
        } else if (mode == 'timeout') {
          await tester.pump(const Duration(seconds: 9));
          await tester.pumpAndSettle();
        }
        expect(find.text('Elegir entrada del campus'), findsOneWidget);
        await tester.tap(find.text('Entrada 2'));
        await tester.pumpAndSettle();
        expect(map!.routeCoordinates!.first, [.002, 0.0]);
        expect(directions.pending, isEmpty);
        expect(gpsReads, 1);
        expect(graphReads, 1);
        gps.complete(position(-.01, 0));
        await tester.pumpAndSettle();
        expect(map!.routeCoordinates!.first, [.002, 0.0]);
        await tester.tap(find.text('Cancelar ruta'));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
      directions.dispose();
      await session.signOut();
      session.dispose();
      ApiClientProvider.reset();
      await tester.binding.setSurfaceSize(null);
    });
  }
}
