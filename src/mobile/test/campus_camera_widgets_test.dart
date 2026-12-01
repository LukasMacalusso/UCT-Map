// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:mapbox_maps_flutter_platform_interface/mapbox_maps_flutter_platform_interface_internal.dart'
    as pi;
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/presentation/screens/admin/admin_campus_screen.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_map_view.dart';
import 'package:uct_map/presentation/screens/map/campuses/campus_camera_policy.dart';

import 'campus_camera_policy_test.dart' show campus, jpId;
import 'navigation_graph_editor_widget_test.dart' show login;
import 'helpers/mock_mapbox_platform.dart';

class _Style implements pi.StylePlatformInterface {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Camera implements pi.MapboxMapPlatformInterface {
  @override
  final pi.StylePlatformInterface style = _Style();
  final bounds = <mb.CameraBoundsOptions>[];
  final fitPoints = <List<mb.Point>>[];
  final paddings = <mb.MbxEdgeInsets>[];
  Completer<mb.CameraOptions>? pending;
  double fitZoom = 15.4;
  @override
  Future<void> setBounds(mb.CameraBoundsOptions options) async {
    bounds.add(options);
  }

  @override
  Future<mb.CameraOptions> cameraForCoordinates(
    List<mb.Point> coordinates,
    mb.MbxEdgeInsets padding,
    double? bearing,
    double? pitch,
  ) async {
    fitPoints.add(coordinates);
    paddings.add(padding);
    return pending?.future ??
        mb.CameraOptions(
          center: mb.Point(coordinates: mb.Position(-72.54728405, -38.7020557)),
          zoom: fitZoom,
        );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  setUp(setupMockMapboxPlatform);
  testWidgets(
    'mapa cercano: GPS exterior, ruta interna, ruta exterior y retorno 3D',
    (tester) async {
      final c = campus(zoom: 0);
      await tester.runAsync(() => loadCampusCameraPolicy(c));
      final key = GlobalKey<CampusMapViewState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusMapView(
              key: key,
              campus: c,
              buildings: const [],
              structures: const [],
              onCampusTap: (_) {},
              onBuildingTap: (_, _) {},
              onStructureTap: (_) {},
            ),
          ),
        ),
      );
      var view = tester.widget<mb.MapWidget>(find.byType(mb.MapWidget));
      expect((view.viewport as mb.CameraViewportState).zoom, 17.3);
      final native = _Camera();
      await tester.runAsync(() async {
        final dynamic callback = view.onMapCreated!;
        await callback(mb.MapboxMap(native));
      });
      await tester.pump();
      expect(native.bounds.last.minZoom, 17);
      expect(native.bounds.last.bounds!.infiniteBounds, isFalse);
      expect(
        (view.viewportController!.state as mb.CameraViewportState)
            .center!
            .coordinates
            .lng,
        closeTo(-72.54728405, 1e-8),
      );
      await key.currentState!.focusOnLocation(-38.7021, -72.5473);
      expect(native.bounds.last.bounds!.infiniteBounds, isFalse);
      await key.currentState!.focusOnLocation(-38.75, -72.6);
      expect(native.bounds.last.bounds!.infiniteBounds, isTrue);
      expect(native.bounds.last.minZoom, 0);
      await key.currentState!.fitRoute([
        [-72.548, -38.702],
        [-72.546, -38.701],
      ]);
      expect(native.bounds.last.bounds!.infiniteBounds, isFalse);
      expect(native.bounds.last.minZoom, closeTo(15.15, 1e-8));
      await key.currentState!.fitRoute([
        [-72.6, -38.75],
        [-72.546, -38.701],
      ]);
      expect(native.bounds.last.bounds!.infiniteBounds, isTrue);
      key.currentState!.restoreCampus3D(c);
      await tester.pump();
      expect(native.bounds.last.minZoom, 17);
      final state = view.viewportController!.state as mb.CameraViewportState;
      expect(state.zoom, 17.3);
      expect(state.pitch, 50);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'una respuesta de ruta tardía no reemplaza el retorno al campus',
    (tester) async {
      final c = campus(zoom: 0);
      await tester.runAsync(() => loadCampusCameraPolicy(c));
      final key = GlobalKey<CampusMapViewState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusMapView(
              key: key,
              campus: c,
              buildings: const [],
              structures: const [],
              onCampusTap: (_) {},
              onBuildingTap: (_, _) {},
              onStructureTap: (_) {},
            ),
          ),
        ),
      );
      final view = tester.widget<mb.MapWidget>(find.byType(mb.MapWidget)),
          native = _Camera();
      await tester.runAsync(() async {
        final dynamic callback = view.onMapCreated!;
        await callback(mb.MapboxMap(native));
      });
      native.pending = Completer<mb.CameraOptions>();
      final pending = key.currentState!.fitRoute([
        [-72.6, -38.75],
        [-72.546, -38.701],
      ]);
      await tester.pump();
      key.currentState!.restoreCampus3D(c);
      await tester.pump();
      native.pending!.complete(mb.CameraOptions(zoom: 12));
      await pending;
      expect(
        (view.viewportController!.state as mb.CameraViewportState).zoom,
        17.3,
      );
      expect(native.bounds.last.bounds!.infiniteBounds, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final withData in [false, true]) {
      testWidgets(
        'calor encuadrado, datos=$withData y cámara estable al actualizar: $size',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          final session = await login('Admin');
          final c = campus(zoom: 0);
          await tester.runAsync(() => loadCampusCameraPolicy(c));
          ApiClientProvider.reset(
            session: session,
            mockClient: MockClient((request) async {
              if (request.url.path == '/api/campus/campuses')
                return http.Response(
                  jsonEncode([
                    {
                      'id': jpId,
                      'name': c.name,
                      'latitude': c.latitude,
                      'longitude': c.longitude,
                      'zoom': 0.0,
                      'pitch': 0.0,
                      'bearing': 0.0,
                    },
                  ]),
                  200,
                );
              if (request.url.path == '/api/campus/buildings/locations')
                return http.Response(
                  jsonEncode([
                    {
                      'id': 'place',
                      'name': 'Sitio de prueba',
                      'location': {'latitude': -38.702, 'longitude': -72.547},
                      'metadata': {
                        'campusId': jpId,
                        'floorsCount': 1,
                        'schedule': '',
                        'services': [],
                      },
                    },
                  ]),
                  200,
                );
              if (request.url.path.contains('/api/incident/'))
                return http.Response(
                  jsonEncode({
                    'items': withData && request.url.path.endsWith('/reports')
                        ? [
                            {
                              'id': 'report-fixture',
                              'userRefId': 'fixture',
                              'structureRefId': 'place',
                              'ticketType': 0,
                              'isActive': true,
                              'reportedAt': '2026-11-30T12:00:00Z',
                              'complaintDetails': {
                                'title': 'Prueba',
                                'description': 'Incidencia de prueba',
                                'status': 0,
                              },
                            },
                          ]
                        : [],
                    'page': 1,
                    'pageSize': 10,
                    'totalCount':
                        withData && request.url.path.endsWith('/reports')
                        ? 1
                        : 0,
                    'totalPages': 0,
                    'hasNextPage': false,
                    'hasPreviousPage': false,
                  }),
                  200,
                );
              return http.Response('[]', 200);
            }),
          );
          await tester.pumpWidget(
            const MaterialApp(home: AdminCampusScreen(heatmapOnly: true)),
          );
          await tester.pumpAndSettle();
          final view = tester.widget<mb.MapWidget>(find.byType(mb.MapWidget));
          expect(
            find.text('Sitio de prueba'),
            withData ? findsOneWidget : findsNothing,
          );
          expect((view.viewport as mb.CameraViewportState).zoom, 17.3);
          final native = _Camera();
          view.onMapCreated!(mb.MapboxMap(native));
          await tester.pumpAndSettle();
          expect(native.fitPoints.single, hasLength(4));
          expect(native.paddings.single.left, 24);
          expect(native.bounds.single.minZoom, closeTo(15.15, 1e-8));
          expect(
            (view.viewportController!.state as mb.CameraViewportState).zoom,
            15.4,
          );
          expect(native.bounds.single.bounds!.infiniteBounds, isFalse);
          // Cambiar el tipo de conteo no reconstruye el mapa ni centra la cámara.
          final previous = tester.element(find.byType(mb.MapWidget));
          final mode = find.text('Objetos');
          expect(mode, findsOneWidget);
          await tester.tap(mode);
          await tester.pumpAndSettle();
          expect(find.text('Sitio de prueba'), findsNothing);
          expect(
            identical(tester.element(find.byType(mb.MapWidget)), previous),
            isTrue,
          );
          expect(native.fitPoints, hasLength(1));
          await tester.pumpWidget(const SizedBox());
          await session.signOut();
          session.dispose();
          ApiClientProvider.reset();
          await tester.binding.setSurfaceSize(null);
        },
      );
    }
  }
  testWidgets(
    'cambio de campus ignora el encuadre de calor anterior pendiente',
    (tester) async {
      final session = await login('Admin');
      final jp = campus(zoom: 0),
          sf = campus(id: 'sf', name: 'San Francisco', zoom: 0);
      await tester.runAsync(() => loadCampusCameraPolicy(jp));
      ApiClientProvider.reset(
        session: session,
        mockClient: MockClient((request) async {
          if (request.url.path == '/api/campus/campuses')
            return http.Response(
              jsonEncode([
                for (final c in [jp, sf])
                  {
                    'id': c.id,
                    'name': c.name,
                    'latitude': c.latitude,
                    'longitude': c.longitude,
                    'zoom': 0.0,
                    'pitch': 0.0,
                    'bearing': 0.0,
                  },
              ]),
              200,
            );
          if (request.url.path.contains('/api/incident/'))
            return http.Response(
              '{"items":[],"page":1,"pageSize":10,"totalCount":0,"totalPages":0}',
              200,
            );
          return http.Response('[]', 200);
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(home: AdminCampusScreen(heatmapOnly: true)),
      );
      await tester.pumpAndSettle();
      final oldView = tester.widget<mb.MapWidget>(find.byType(mb.MapWidget));
      final oldNative = _Camera()..pending = Completer<mb.CameraOptions>();
      oldView.onMapCreated!(mb.MapboxMap(oldNative));
      await tester.pump();
      expect(oldNative.fitPoints, hasLength(1));
      final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      );
      dropdown.onChanged!('sf');
      await tester.pumpAndSettle();
      final currentView = tester.widget<mb.MapWidget>(
        find.byType(mb.MapWidget),
      );
      final currentNative = _Camera();
      currentView.onMapCreated!(mb.MapboxMap(currentNative));
      await tester.pumpAndSettle();
      oldNative.pending!.complete(
        mb.CameraOptions(
          center: mb.Point(coordinates: mb.Position(0, 0)),
          zoom: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(oldNative.bounds, isEmpty);
      expect(currentNative.bounds, hasLength(1));
      expect(
        (currentView.viewportController!.state as mb.CameraViewportState).zoom,
        15.4,
      );
      await tester.pumpWidget(const SizedBox());
      await session.signOut();
      session.dispose();
      ApiClientProvider.reset();
    },
  );
}
