import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_config.dart';
import 'package:uct_map/core/network/api_exception.dart';
import 'package:uct_map/data/models/lost_object_dto.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/entities/lost_object.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/lost_objects_repository.dart';
import 'package:uct_map/presentation/screens/admin/admin_categories_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_rooms_screen.dart';
import 'package:uct_map/presentation/screens/admin/admin_structures_screen.dart';
import 'package:uct_map/presentation/screens/admin/campus_location_picker_screen.dart';
import 'package:uct_map/presentation/screens/lost_objects/lost_object_detail_screen.dart';

import 'helpers/mock_mapbox_platform.dart';

class _MemTokenStorage implements TokenStorage {
  String? _tok;
  @override
  Future<void> clear() async => _tok = null;
  @override
  Future<String?> read() async => _tok;
  @override
  Future<void> save(String token) async => _tok = token;
}

Future<void> _withSignedInUser({
  required WidgetTester tester,
  required String userId,
  required String role,
  http.Client? mockClient,
  required Future<void> Function() body,
}) async {
  final session = SessionController(storage: _MemTokenStorage());
  ApiClientProvider.reset(
    session: session,
    mockClient: mockClient,
    config: ApiConfig(baseUrl: 'http://localhost'),
  );
  await session.ready;
  final payload = {
    'sub': userId,
    'email': '$userId@uct.cl',
    'role': role,
    'exp':
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000,
    'iss': 'https://identity-api',
    'aud': 'api-gateway',
  };
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final c = base64Url.encode(utf8.encode(jsonEncode(payload)));
  await session.signInReal(
    AuthLoginResult(
      userId: userId,
      email: '$userId@uct.cl',
      token: '$h.$c.sig',
    ),
  );
  try {
    await body();
  } finally {
    await ApiClientProvider.session.signOut();
    await tester.pump();
  }
}

class _FakeLostObjectsRepo implements LostObjectsRepository {
  LostObject? item;
  Object? error;

  @override
  Future<LostObject> getLostObjectById(String id) async {
    if (error != null) throw error!;
    return item!;
  }

  @override
  Future<CreateLostObjectResponse> createLostObject(CreateLostObjectDto dto) {
    throw UnimplementedError();
  }

  @override
  Future<PaginatedLostObjectsResponse> getLostObjects({
    LostObjectFilterParams? filter,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> updateStatus(String id, LostObjectStatus newStatus) async {}

  @override
  Future<void> deleteLostObject(String id) async {}
}

void _clearSnackBars(WidgetTester tester) {
  final scaffolds = find.byType(Scaffold);
  if (scaffolds.evaluate().isNotEmpty) {
    ScaffoldMessenger.maybeOf(tester.element(scaffolds.first))
        ?.clearSnackBars();
  }
}

void main() {
  setUp(() {
    setupMockMapboxPlatform();
  });

  tearDown(() {
    ApiClientProvider.reset(
      session: SessionController(storage: _MemTokenStorage()),
    );
  });

  group('LostObjectDetailScreen', () {
    testWidgets('renderiza detalle con foto, fecha y reportedByMe', (
      tester,
    ) async {
      final repo = _FakeLostObjectsRepo()
        ..item = LostObject(
          id: 'lo-1',
          title: 'Mochila Azul',
          description: 'Encontrada en biblioteca',
          status: LostObjectStatus.pending,
          photoUrl: 'https://example.com/photo.jpg',
          structureId: 's-1',
          date: DateTime(2026, 11, 10),
        );

      await _withSignedInUser(
        tester: tester,
        userId: 'u-stu',
        role: 'Student',
        mockClient: MockClient((_) async => http.Response('[]', 200)),
        body: () async {
          await tester.pumpWidget(
            MaterialApp(
              home: LostObjectDetailScreen(
                objectId: 'lo-1',
                repository: repo,
                reportedByMe: true,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.text('Mochila Azul'), findsOneWidget);
          expect(find.text('Encontrada en biblioteca'), findsOneWidget);
          expect(find.text('Vinculado a uno de tus reportes.'), findsOneWidget);
          expect(find.text('10/11/2026'), findsOneWidget);
        },
      );
    });

    testWidgets('muestra mensaje 404 y error genérico', (tester) async {
      final repo = _FakeLostObjectsRepo()
        ..error = const NotFoundException('No existe');

      await _withSignedInUser(
        tester: tester,
        userId: 'u-stu',
        role: 'Student',
        mockClient: MockClient((_) async => http.Response('[]', 200)),
        body: () async {
          await tester.pumpWidget(
            MaterialApp(
              home: LostObjectDetailScreen(
                objectId: 'lo-404',
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Este objeto ya no está disponible.'),
            findsOneWidget,
          );

          repo.error = Exception('fallo');
          await tester.pumpWidget(
            MaterialApp(
              home: LostObjectDetailScreen(
                objectId: 'lo-500',
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('No se pudo cargar el objeto.'), findsOneWidget);
        },
      );
    });
  });

  group('AdminRoomsScreen', () {
    testWidgets('lista salas, filtra por piso, crea, edita, elimina y cierra', (
      tester,
    ) async {
      final rooms = <Map<String, Object?>>[
        {
          'id': 'r-1',
          'buildingId': 'b-1',
          'name': 'Sala 101',
          'floor': 1,
          'categoryId': 'cat-1',
        },
        {
          'id': 'r-2',
          'buildingId': 'b-1',
          'name': 'Lab 201',
          'floor': 2,
          'categoryId': 'cat-missing',
        },
      ];

      final mockClient = MockClient((req) async {
        final p = req.url.path;
        if (p == '/api/campus/buildings/b-1/rooms' && req.method == 'GET') {
          return http.Response(jsonEncode(rooms), 200);
        }
        if (p == '/api/campus/categories' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {'id': 'cat-1', 'name': 'Aulas', 'icon': 'room', 'order': 0},
            ]),
            200,
          );
        }
        if (p == '/api/campus/rooms' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'id': 'r-3', ...body}), 201);
        }
        if (p.startsWith('/api/campus/rooms/') && req.method == 'PUT') {
          return http.Response('', 204);
        }
        if (p.startsWith('/api/campus/rooms/') && req.method == 'DELETE') {
          return http.Response('', 204);
        }
        return http.Response('[]', 200);
      });

      await _withSignedInUser(
        tester: tester,
        userId: 'u-admin',
        role: 'Admin',
        mockClient: mockClient,
        body: () async {
          int? poppedMaxFloor;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    poppedMaxFloor = await Navigator.push<int>(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => const AdminRoomsScreen(
                          buildingId: 'b-1',
                          buildingName: 'Edificio A',
                          floorsCount: 3,
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir Salas'),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Abrir Salas'));
          await tester.pumpAndSettle();
          expect(find.text('Sala 101'), findsOneWidget);
          expect(find.text('Lab 201'), findsOneWidget);

          // Crear sala
          await tester.tap(find.byTooltip('Crear sala'));
          await tester.pumpAndSettle();
          expect(find.text('Nueva sala'), findsOneWidget);
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          expect(find.text('Campo obligatorio'), findsOneWidget);

          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nombre de la sala'),
            'Sala 301',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Piso (1–3)'),
            '99',
          );
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          expect(find.text('Piso fuera del edificio'), findsOneWidget);

          await tester.enterText(
            find.widgetWithText(TextFormField, 'Piso (1–3)'),
            '3',
          );
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();

          // Editar sala (con categoría no disponible)
          await tester.tap(find.byTooltip('Editar sala').last);
          await tester.pumpAndSettle();
          expect(find.text('Editar sala'), findsOneWidget);
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();

          // Eliminar sala
          await tester.tap(find.byTooltip('Eliminar sala').first);
          await tester.pumpAndSettle();
          expect(find.text('Eliminar sala'), findsOneWidget);
          await tester.tap(find.text('Eliminar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();

          // Cerrar con Listo
          await tester.tap(find.text('Listo'));
          await tester.pumpAndSettle();
          expect(poppedMaxFloor, 2);
        },
      );
    });

    testWidgets('muestra estado vacío y error de carga', (tester) async {
      var fail = true;
      final mockClient = MockClient((_) async {
        if (fail) return http.Response('err', 500);
        return http.Response('[]', 200);
      });

      await _withSignedInUser(
        tester: tester,
        userId: 'u-admin',
        role: 'Admin',
        mockClient: mockClient,
        body: () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: AdminRoomsScreen(
                buildingId: 'b-1',
                buildingName: 'Edificio A',
                floorsCount: 2,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('No se pudieron cargar las salas. Reintentar'),
            findsOneWidget,
          );

          fail = false;
          await tester.pumpWidget(
            MaterialApp(
              home: AdminRoomsScreen(
                key: UniqueKey(),
                buildingId: 'b-2',
                buildingName: 'Edificio B',
                floorsCount: 2,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Este edificio todavía no tiene salas.'),
            findsOneWidget,
          );
        },
      );
    });
  });

  group('AdminCategoriesScreen', () {
    testWidgets('lista categorías, crea, edita y elimina (incluyendo 409)', (
      tester,
    ) async {
      var failDelete409 = true;
      final categories = <Map<String, Object?>>[
        {
          'id': 'cat-1',
          'name': 'Baños',
          'icon': 'wc',
          'description': 'Servicios',
          'order': 0,
        },
        {
          'id': 'cat-2',
          'name': 'Salas',
          'icon': 'room',
          'description': '',
          'order': 1,
        },
      ];

      final mockClient = MockClient((req) async {
        final p = req.url.path;
        if (p == '/api/campus/categories' && req.method == 'GET') {
          return http.Response(jsonEncode(categories), 200);
        }
        if (p == '/api/campus/categories' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'id': 'cat-3', ...body}), 201);
        }
        if (p.startsWith('/api/campus/categories/') && req.method == 'PUT') {
          return http.Response('', 204);
        }
        if (p.startsWith('/api/campus/categories/') && req.method == 'DELETE') {
          if (failDelete409) {
            return http.Response(
              jsonEncode({'title': 'Conflict', 'status': 409}),
              409,
            );
          }
          return http.Response('', 204);
        }
        return http.Response('[]', 200);
      });

      await _withSignedInUser(
        tester: tester,
        userId: 'u-admin',
        role: 'Admin',
        mockClient: mockClient,
        body: () async {
          await tester.pumpWidget(
            const MaterialApp(home: AdminCategoriesScreen()),
          );
          await tester.pumpAndSettle();
          expect(find.text('Baños'), findsOneWidget);

          // Crear categoría
          await tester.tap(find.byTooltip('Crear categoría'));
          await tester.pumpAndSettle();
          expect(find.text('Nueva categoría'), findsOneWidget);
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          expect(find.text('Campo obligatorio'), findsOneWidget);

          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nombre'),
            'Casino',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Descripción opcional'),
            'Alimentación',
          );
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();

          // Editar categoría
          await tester.tap(find.byTooltip('Editar').first);
          await tester.pumpAndSettle();
          expect(find.text('Editar categoría'), findsOneWidget);
          await tester.tap(find.text('Guardar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();

          // Eliminar categoría (409 conflict primero, luego 204)
          await tester.tap(find.byTooltip('Eliminar').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            find.text(
              'La categoría no se puede eliminar por sus dependencias.',
            ),
            findsOneWidget,
          );
          _clearSnackBars(tester);
          await tester.pump();

          failDelete409 = false;
          await tester.tap(find.byTooltip('Eliminar').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _clearSnackBars(tester);
          await tester.pump();
        },
      );
    });
  });

  group('AdminStructuresScreen & CampusLocationPickerScreen', () {
    testWidgets(
      'lista estructuras, crea/edita usando selector de ubicación y elimina',
      (tester) async {
        const campus = Campus(
          id: 'c-1',
          name: 'Campus Norte',
          address: 'Av. Rudecindo Ortega 02950',
          latitude: -38.702,
          longitude: -72.548,
        );
        var failDelete404 = true;
        final structures = <Map<String, Object?>>[
          {
            'id': 's-1',
            'campusId': 'c-1',
            'name': 'Gimnasio',
            'categoryId': 'cat-1',
            'latitude': -38.702,
            'longitude': -72.548,
          },
        ];

        final mockClient = MockClient((req) async {
          final p = req.url.path;
          if (p == '/api/campus/structures' && req.method == 'GET') {
            return http.Response(jsonEncode(structures), 200);
          }
          if (p == '/api/campus/categories' && req.method == 'GET') {
            return http.Response(
              jsonEncode([
                {
                  'id': 'cat-1',
                  'name': 'Deportes',
                  'icon': 'sport',
                  'order': 0,
                },
              ]),
              200,
            );
          }
          if (p == '/api/campus/structures' && req.method == 'POST') {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(jsonEncode({'id': 's-2', ...body}), 201);
          }
          if (p.startsWith('/api/campus/structures/') && req.method == 'PUT') {
            return http.Response('', 204);
          }
          if (p.startsWith('/api/campus/structures/') &&
              req.method == 'DELETE') {
            if (failDelete404) {
              return http.Response('Not found', 404);
            }
            return http.Response('', 204);
          }
          return http.Response('[]', 200);
        });

        await _withSignedInUser(
          tester: tester,
          userId: 'u-admin',
          role: 'Admin',
          mockClient: mockClient,
          body: () async {
            await tester.pumpWidget(
              const MaterialApp(home: AdminStructuresScreen(campus: campus)),
            );
            await tester.pumpAndSettle();
            expect(find.text('Gimnasio'), findsOneWidget);

            // Crear estructura y abrir selector de ubicación en el mapa
            await tester.tap(find.byTooltip('Crear estructura'));
            await tester.pumpAndSettle();
            expect(find.text('Nueva estructura'), findsOneWidget);

            await tester.tap(find.text('Guardar'));
            await tester.pump();
            expect(find.text('Campo obligatorio'), findsOneWidget);

            await tester.tap(find.text('Elegir ubicación en el mapa'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.byType(CampusLocationPickerScreen), findsOneWidget);
            expect(find.text('Usar ubicación del marcador'), findsOneWidget);
            await tester.tap(find.text('Usar ubicación del marcador'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            if (find.byType(CampusLocationPickerScreen).evaluate().isNotEmpty) {
              _clearSnackBars(tester);
              await tester.pageBack();
              await tester.pumpAndSettle();
            }

            await tester.enterText(
              find.widgetWithText(TextFormField, 'Nombre'),
              'Cancha Sur',
            );
            await tester.tap(find.text('Guardar'));
            await tester.pumpAndSettle();
            _clearSnackBars(tester);
            await tester.pump();

            // Editar estructura existente
            await tester.tap(find.byTooltip('Editar').first);
            await tester.pumpAndSettle();
            expect(find.text('Editar estructura'), findsOneWidget);
            await tester.tap(find.text('Guardar'));
            await tester.pumpAndSettle();
            _clearSnackBars(tester);
            await tester.pump();

            // Eliminar estructura (404 primero, luego 204)
            await tester.tap(find.byTooltip('Eliminar').first);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Eliminar'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(
              find.text('La estructura ya no existe. Actualiza la lista.'),
              findsOneWidget,
            );
            _clearSnackBars(tester);
            await tester.pump();

            failDelete404 = false;
            await tester.tap(find.byTooltip('Eliminar').first);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Eliminar'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            _clearSnackBars(tester);
            await tester.pump();
          },
        );
      },
    );
  });
}
