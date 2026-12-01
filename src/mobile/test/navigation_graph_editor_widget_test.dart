import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/navigation/app_routes.dart';
import 'package:uct_map/data/services/local_navigation_graph_store.dart';
import 'package:uct_map/data/models/campus_location_dto.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/presentation/screens/admin/navigation_graph_editor_screen.dart';
import 'package:uct_map/presentation/screens/login/access_denied_view.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_map_view.dart';

class _Storage implements TokenStorage {
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> save(String token) async {}
}

Future<SessionController> login(String role) async {
  final session = SessionController(storage: _Storage());
  await session.ready;
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value)));
  await session.signInReal(
    AuthLoginResult(
      userId: 'fixture',
      email: 'fixture@uct.cl',
      token:
          '${encode({'alg': 'HS256'})}.${encode({'sub': 'fixture', 'email': 'fixture@uct.cl', 'role': role, 'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000, 'iss': 'https://identity-api', 'aud': 'api-gateway'})}.signature',
    ),
  );
  return session;
}

void main() {
  for (final role in [
    'Student',
    'Teacher',
    'ObjectsOfficer',
    'ComplaintsOfficer',
  ]) {
    testWidgets(
      '$role no abre editor por ruta ni acceso directo ni consulta Campus',
      (tester) async {
        final session = await login(role);
        var requests = 0;
        ApiClientProvider.reset(
          session: session,
          mockClient: MockClient((_) async {
            requests++;
            return http.Response('[]', 200);
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            onGenerateRoute: AppRoutes.onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.navigationGraphEditor,
                  ),
                  child: const Text("Abrir editor"),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Abrir editor'));
        await tester.pumpAndSettle();
        expect(find.byType(AccessDeniedView), findsOneWidget);
        expect(requests, 0);
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: const NavigationGraphEditorScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AccessDeniedView), findsOneWidget);
        expect(requests, 0);
        await tester.pumpWidget(const SizedBox());
        await session.signOut();
        session.dispose();
        ApiClientProvider.reset();
      },
    );
  }
  testWidgets(
    'Admin crea, conecta, mueve, deshace, guarda y recupera borrador sin Mapbox ni GPS',
    (tester) async {
      final session = await login('Admin');
      const campusId = '855f802e-311d-418e-b1a3-80cc2c360625';
      final memory = <String, String>{
        'uct_navigation_v1_draft_$campusId': jsonEncode({
          'formatVersion': 1,
          'campusId': campusId,
          'version': 1,
          'nodes': [],
          'edges': [],
          'accesses': [],
        }),
      };
      final store = LocalNavigationGraphStore(
        readValue: (k) async => memory[k],
        writeValue: (k, v) async {
          memory[k] = v;
        },
        canWrite: () => true,
      );
      ApiClientProvider.reset(
        session: session,
        mockClient: MockClient((request) async {
          if (request.url.path.endsWith('/campuses'))
            return http.Response(
              jsonEncode([
                {
                  'id': 'sf',
                  'name': 'San Francisco',
                  'latitude': -38.7,
                  'longitude': -72.5,
                },
                {
                  'id': campusId,
                  'name': 'San Juan Pablo II',
                  'latitude': -38.70206,
                  'longitude': -72.54728,
                },
              ]),
              200,
            );
          return http.Response('[]', 200);
        }),
      );
      CampusMapView? map;
      Widget app() => MaterialApp(
        home: NavigationGraphEditorScreen(
          store: store,
          mapBuilder: (value) {
            map = value;
            return const SizedBox.expand();
          },
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(map!.campus!.id, campusId);
      expect(find.textContaining('0 nodos · 0 caminos'), findsOneWidget);
      await tester.tap(find.text('Añadir'));
      await tester.pump();
      map!.onEditorMapTap!(
        const CampusCoordinateDto(latitude: -38.702, longitude: -72.547),
      );
      await tester.pump();
      map!.onEditorMapTap!(
        const CampusCoordinateDto(latitude: -38.7021, longitude: -72.547),
      );
      await tester.pump();
      List<String> nodeIds() =>
          ((jsonDecode(map!.editorGeoJson!)['features'] as List)
                  .where((f) => f['properties']['kind'] == 'node')
                  .map((f) => f['properties']['id'] as String))
              .toList();
      final ids = nodeIds();
      await tester.tap(find.text('Conectar'));
      await tester.pump();
      map!.onEditorNodeTap!(ids.first);
      await tester.pump();
      map!.onEditorNodeTap!(ids.last);
      await tester.pump();
      expect(find.textContaining('2 nodos · 1 caminos'), findsOneWidget);
      await tester.tap(find.text('Seleccionar'));
      await tester.pump();
      final edgeId =
          (jsonDecode(map!.editorGeoJson!)['features'] as List).firstWhere(
                (f) => f['properties']['kind'] == 'edge',
              )['properties']['id']
              as String;
      map!.onEditorEdgeTap!(
        edgeId,
        const CampusCoordinateDto(latitude: -38.70205, longitude: -72.547),
      );
      await tester.pump();
      await tester.tap(find.text('Dividir camino'));
      await tester.pump();
      map!.onEditorMapTap!(
        const CampusCoordinateDto(latitude: -38.70205, longitude: -72.547),
      );
      await tester.pump();
      expect(find.textContaining('3 nodos · 2 caminos'), findsOneWidget);
      // Tras dividir queda seleccionado el nuevo nodo, nunca la arista eliminada.
      await tester.tap(find.text('Propiedades'));
      await tester.pumpAndSettle();
      expect(find.text('Propiedades del nodo'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip('Deshacer'));
      await tester.pump();
      expect(find.textContaining('2 nodos · 1 caminos'), findsOneWidget);
      await tester.tap(find.text('Mover'));
      await tester.pump();
      map!.onEditorNodeTap!(ids.first);
      await tester.pump();
      map!.onEditorMapTap!(
        const CampusCoordinateDto(latitude: -38.7022, longitude: -72.547),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Deshacer'));
      await tester.pump();
      await tester.tap(find.byTooltip('Guardar borrador'));
      await tester.pumpAndSettle();
      expect(await store.readDraft(campusId), isNotNull);
      expect(await store.readActive(campusId), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.textContaining('2 nodos · 1 caminos'), findsOneWidget);
      // Al salir de la sesión se retira el editor y deja de admitir operaciones.
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationGraphEditorScreen), findsOneWidget);
      expect(find.text('Añadir'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      ApiClientProvider.reset();
    },
  );
}
