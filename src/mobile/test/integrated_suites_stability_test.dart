import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/config/env_config.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_config.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/main.dart';
import 'package:uct_map/presentation/navigation/main_navigation_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_buildings_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_categories_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_rooms_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_structures_screen.dart';
import 'package:uct_map/presentation/screens/login/auth_required_view.dart';
import 'package:uct_map/presentation/screens/login/login_page.dart';
import 'package:uct_map/presentation/screens/login/session_required_view.dart';
import 'package:uct_map/presentation/screens/lost_objects/lost_object_detail_screen.dart';
import 'package:uct_map/presentation/screens/profile/profile_screen.dart';
import 'package:uct_map/presentation/screens/roles/admin_user_detail_screen.dart';
import 'package:uct_map/presentation/widgets/custom_drawer.dart';
import 'package:uct_map/presentation/widgets/uct_logo.dart';

import 'helpers/mock_mapbox_platform.dart';

class _MemoryTokenStorage implements TokenStorage {
  String? _token;
  @override
  Future<void> clear() async => _token = null;
  @override
  Future<String?> read() async => _token;
  @override
  Future<void> save(String token) async => _token = token;
}

class _MockAuthRepo implements AuthRepository {
  @override
  Future<AuthLoginResult> login({
    required String email,
    required String password,
  }) async {
    return AuthLoginResult(
      userId: 'u-integration-test',
      email: email,
      token: generateJwt(email, userId: 'u-integration-test'),
    );
  }

  static String generateJwt(
    String email, {
    String userId = 'u-test',
    String role = 'estudiante',
  }) {
    String b64(Object o) =>
        base64Encode(utf8.encode(jsonEncode(o)))
            .replaceAll('+', '-')
            .replaceAll('/', '_')
            .replaceAll('=', '');
    final exp =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    return "${b64({'alg': 'none'})}.${b64({'sub': userId, 'email': email, 'role': role, 'exp': exp, 'iss': EnvConfig.jwtIssuer, 'aud': EnvConfig.jwtAudience})}.x";
  }
}

Future<void> _withGuestSession(
  WidgetTester tester,
  Future<void> Function(SessionController session) body,
) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final session = SessionController(storage: _MemoryTokenStorage());
  await session.ready;
  ApiClientProvider.initialize(
    session,
    config: ApiConfig(baseUrl: 'http://localhost'),
    innerClient: MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/campus/campuses') {
        return http.Response('[]', 200);
      }
      if (request.method == 'GET' &&
          const {
            '/api/incident/reports',
            '/api/incident/lost-objects',
          }.contains(request.url.path)) {
        return http.Response(
          jsonEncode({
            'items': [],
            'totalCount': 0,
            'page': 1,
            'pageSize': 10,
            'totalPages': 0,
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    }),
  );
  try {
    await body(session);
  } finally {
    await session.signOut();
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    ApiClientProvider.reset();
  }
}

void main() {
  setUpAll(() {
    setupMockMapboxPlatform();
  });

  group('Flujos integrados E2E de aplicación móvil', () {
    testWidgets('Flujo 1: Inicio de app y navegación completa entre tabs', (
      tester,
    ) async {
      await _withGuestSession(tester, (_) async {
        await tester.pumpWidget(UctMapApp(authRepository: _MockAuthRepo()));
        await tester.pumpAndSettle();

        expect(find.byType(MainNavigationScreen), findsOneWidget);
        expect(find.text('Mapa del Campus'), findsOneWidget);
        expect(find.text('Mapa'), findsOneWidget);
        expect(find.text('Buscar'), findsOneWidget);
        expect(find.text('Objetos'), findsOneWidget);
        expect(find.text('Reportes'), findsOneWidget);
        expect(find.text('Inicio'), findsOneWidget);
        expect(find.byTooltip('Ver perfil'), findsOneWidget);

        await tester.tap(find.text('Buscar'));
        await tester.pumpAndSettle();
        expect(find.text('Búsqueda'), findsOneWidget);

        await tester.tap(find.text('Objetos'));
        await tester.pumpAndSettle();
        expect(find.text('Objetos Perdidos'), findsOneWidget);
        expect(find.byType(SessionRequiredView), findsOneWidget);

        await tester.tap(find.text('Reportes'));
        await tester.pumpAndSettle();
        expect(find.text('Reportes de Incidencias'), findsOneWidget);
        expect(find.byType(SessionRequiredView), findsOneWidget);

        await tester.tap(find.byTooltip('Ver perfil'));
        await tester.pumpAndSettle();
        expect(find.text('Mi Perfil'), findsOneWidget);
        expect(find.byType(ProfileScreen), findsNothing);
        final profileLogin = find.byKey(const ValueKey('authGateLoginButton'));
        expect(profileLogin, findsOneWidget);
        await tester.tap(profileLogin);
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
        expect(find.byType(AuthRequiredView), findsOneWidget);

        await tester.tap(find.text('Mapa'));
        await tester.pumpAndSettle();
        expect(find.text('Mapa del Campus'), findsOneWidget);
      });
    });

    testWidgets(
      'Flujo 2: Menú lateral CustomDrawer e interacción institucional',
      (tester) async {
        await _withGuestSession(tester, (_) async {
          await tester.pumpWidget(UctMapApp(authRepository: _MockAuthRepo()));
          await tester.pumpAndSettle();

          final logoFinder = find.byType(UctLogo).first;
          expect(logoFinder, findsOneWidget);
          await tester.tap(logoFinder);
          await tester.pumpAndSettle();

          expect(find.byType(CustomDrawer), findsOneWidget);
          expect(find.text('UCT Map'), findsOneWidget);
          expect(find.text('Universidad Católica de Temuco'), findsOneWidget);
          expect(find.text('Inicio y Accesos Rápidos'), findsOneWidget);

          tester.firstState<ScaffoldState>(find.byType(Scaffold)).closeDrawer();
          await tester.pumpAndSettle();
          expect(find.byType(CustomDrawer), findsNothing);
        });
      },
    );

    testWidgets(
      'Flujo 3: Protección de sesión, navegación a Login y autenticación',
      (tester) async {
        await _withGuestSession(tester, (session) async {
          await tester.pumpWidget(UctMapApp(authRepository: _MockAuthRepo()));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Reportes'));
          await tester.pumpAndSettle();

          expect(find.byType(SessionRequiredView), findsOneWidget);
          final loginBtn = find.byKey(const ValueKey('authGateLoginButton'));
          expect(loginBtn, findsOneWidget);

          await tester.tap(loginBtn);
          await tester.pumpAndSettle();
          expect(find.byType(LoginPage), findsOneWidget);

          final backBtn = find.byTooltip('Volver');
          if (backBtn.evaluate().isNotEmpty) {
            await tester.tap(backBtn);
            await tester.pumpAndSettle();
          }

          const testEmail = 'estudiante@alu.uct.cl';
          const testUserId = 'u-e2e';
          await session.signInReal(
            AuthLoginResult(
              userId: testUserId,
              email: testEmail,
              token: _MockAuthRepo.generateJwt(testEmail, userId: testUserId),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(AuthRequiredView), findsNothing);
        });
      },
    );
  });

  group('Estabilidad de recarga y reintento en vistas de detalle y admin', () {
    testWidgets(
      'Reintentar y Actualizar no lanzan FlutterError por setState con Future',
      (tester) async {
        final session = SessionController(storage: _MemoryTokenStorage());
        await session.ready;
        var failEndpoints = true;
        ApiClientProvider.initialize(
          session,
          config: ApiConfig(baseUrl: 'http://localhost'),
          innerClient: MockClient((req) async {
            final p = req.url.path;
            if (failEndpoints) {
              return http.Response('error', 500);
            }
            if (p == '/api/incident/lost-objects/lo-1') {
              return http.Response(
                jsonEncode({
                  'id': 'lo-1',
                  'title': 'Mochila',
                  'description': 'Azul',
                  'status': 'Pending',
                  'photoUrl': '',
                  'structureId': 's-1',
                }),
                200,
              );
            }
            if (p == '/api/identity/u-2') {
              return http.Response(
                jsonEncode({
                  'userId': 'u-2',
                  'name': 'Usuario Dos',
                  'email': 'dos@uct.cl',
                  'role': 'Student',
                  'isSuspended': false,
                }),
                200,
              );
            }
            return http.Response('[]', 200);
          }),
        );

        await session.signInReal(
          AuthLoginResult(
            userId: 'admin-1',
            email: 'admin@uct.cl',
            token: _MockAuthRepo.generateJwt(
              'admin@uct.cl',
              userId: 'admin-1',
              role: 'Admin',
            ),
          ),
        );

        try {
          // 1. LostObjectDetailScreen: Reintentar y Actualizar
          await tester.pumpWidget(
            const MaterialApp(home: LostObjectDetailScreen(objectId: 'lo-1')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Reintentar'), findsOneWidget);
          failEndpoints = false;
          await tester.tap(find.text('Reintentar'));
          await tester.pumpAndSettle();
          expect(find.text('Mochila'), findsOneWidget);
          await tester.tap(find.byTooltip('Actualizar objeto'));
          await tester.pumpAndSettle();

          // 2. AdminUserDetailScreen: Reintentar y Actualizar
          failEndpoints = true;
          await tester.pumpWidget(
            const MaterialApp(home: AdminUserDetailScreen(userId: 'u-2')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Reintentar'), findsOneWidget);
          failEndpoints = false;
          await tester.tap(find.text('Reintentar'));
          await tester.pumpAndSettle();
          expect(find.text('Usuario Dos'), findsOneWidget);
          await tester.tap(find.byTooltip('Actualizar cuenta'));
          await tester.pumpAndSettle();

          // 3. AdminRoomsScreen, AdminCategoriesScreen, AdminStructuresScreen, AdminBuildingsScreen
          const campus = Campus(
            id: 'c-1',
            name: 'Campus Norte',
            address: 'Av. Rudecindo Ortega 02950',
            latitude: -38.702,
            longitude: -72.548,
          );
          for (final widget in <Widget>[
            const AdminRoomsScreen(
              buildingId: 'b-1',
              buildingName: 'Edificio A',
              floorsCount: 2,
            ),
            const AdminCategoriesScreen(),
            const AdminStructuresScreen(campus: campus),
            const AdminBuildingsScreen(campus: campus),
          ]) {
            await tester.pumpWidget(MaterialApp(home: widget));
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Actualizar'));
            await tester.pumpAndSettle();
          }
        } finally {
          await session.signOut();
          await tester.pumpWidget(const SizedBox());
          session.dispose();
          ApiClientProvider.reset();
        }
      },
    );
  });
}
