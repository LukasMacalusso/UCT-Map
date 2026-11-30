import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/navigation/app_routes.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_config.dart';
import 'package:uct_map/core/network/api_endpoints.dart';
import 'package:uct_map/data/datasources/lost_objects_remote_ds.dart';
import 'package:uct_map/data/datasources/reports_remote_ds.dart';
import 'package:uct_map/data/models/lost_object_dto.dart';
import 'package:uct_map/data/models/report_dto.dart';
import 'package:uct_map/data/repositories/lost_objects_repository_impl.dart';
import 'package:uct_map/data/repositories/reports_repository_impl.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/booking_interval.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/entities/campus_map_target.dart';
import 'package:uct_map/domain/entities/lost_object.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/professor.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/teacher_workload.dart';
import 'package:uct_map/domain/entities/ticket.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';
import 'package:uct_map/presentation/screens/professors/consultation_booking_screen.dart';
import 'package:uct_map/presentation/screens/professors/professor_detail_screen.dart';
import 'package:uct_map/presentation/screens/search/search_screen.dart';
import 'package:uct_map/presentation/widgets/custom_drawer.dart';
import 'package:uct_map/presentation/widgets/uct_logo.dart';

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
  ApiClientProvider.reset(session: session, mockClient: mockClient);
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

class _FakeScheduleRepository implements ScheduleRepository {
  @override
  Future<List<Professor>> getProfessors() async => [];

  @override
  Future<List<OfficeHour>> getOfficeHours(String teacherId) async => [];

  @override
  Future<List<ScheduleMeeting>> getMyMeetings({
    DateTime? from,
    DateTime? to,
  }) async => [];

  @override
  Future<TeacherWorkload> getMyWorkload({
    required DateTime from,
    required DateTime to,
  }) async => TeacherWorkload(
    teacherRefId: 'p-1',
    from: from,
    to: to,
    weeklyOfficeHourMinutes: 60,
    meetingCount: 0,
    officeHours: const [],
    meetings: const [],
  );

  @override
  Future<List<BookingInterval>> getBusyIntervals({
    required String teacherId,
    required DateTime date,
  }) async => const [];

  @override
  Future<ScheduleMeeting> createMeeting({
    required String teacherRefId,
    required String structureRefId,
    required DateTime scheduledAt,
    String? studentRefId,
    int durationMinutes = 30,
  }) async {
    return ScheduleMeeting(
      id: 'm-1',
      teacherRefId: teacherRefId,
      studentRefId: studentRefId ?? 'u-1',
      structureRefId: structureRefId,
      scheduledAt: scheduledAt,
      durationMinutes: durationMinutes,
      status: MeetingStatus.pending,
    );
  }

  @override
  Future<bool> updateMeetingStatus(
    String meetingId,
    MeetingStatus status,
  ) async => true;
}

void main() {
  tearDown(() {
    ApiClientProvider.reset();
  });

  group('UctLogo & CustomDrawer', () {
    testWidgets('UctLogo renders fallback container when asset missing', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: UctLogo(height: 48, width: 48))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UctLogo), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('CustomDrawer navigates tabs, role entries and shortcuts', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'u-admin',
        role: 'Admin',
        body: () async {
          final selectedTabs = <int>[];
          final pushedRoutes = <String>[];

          tester.view.physicalSize = const Size(800, 1400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              onGenerateRoute: (settings) {
                pushedRoutes.add(settings.name ?? '');
                final returnVal = switch (settings.name) {
                  AppRoutes.professors => 0,
                  AppRoutes.savedPlaces => 0,
                  AppRoutes.myReports => 3,
                  AppRoutes.myLostItems => 2,
                  _ => null,
                };
                return MaterialPageRoute<Object?>(
                  builder: (ctx) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.pop(ctx, returnVal),
                      child: Text('Route ${settings.name}'),
                    ),
                  ),
                );
              },
              home: Scaffold(
                drawer: CustomDrawer(
                  currentIndex: 0,
                  onSelectTab: selectedTabs.add,
                ),
                body: Builder(
                  builder: (ctx) => TextButton(
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          );

          Future<void> openAndTap(String label) async {
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await tester.ensureVisible(find.text(label));
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
          }

          await openAndTap('Inicio y Accesos Rápidos');
          await openAndTap('Búsqueda de Espacios');
          await openAndTap('Objetos Perdidos');
          await openAndTap('Reportes de Incidencias');
          await openAndTap('Mi Perfil');
          expect(selectedTabs, containsAll([5, 1, 2, 3, 4]));

          await openAndTap('Administrar usuarios');
          expect(pushedRoutes, contains(AppRoutes.manageUsers));
          await tester.tap(find.text('Route ${AppRoutes.manageUsers}'));
          await tester.pumpAndSettle();

          for (final entry in [
            ('Administrar campus', AppRoutes.manageCampus),
            ('Directorio de Profesores', AppRoutes.professors),
            ('Mis Reportes', AppRoutes.myReports),
            ('Objetos Reportados', AppRoutes.myLostItems),
            ('Configuración', AppRoutes.profileSettings),
          ]) {
            await openAndTap(entry.$1);
            expect(pushedRoutes, contains(entry.$2));
            await tester.tap(find.text('Route ${entry.$2}'));
            await tester.pumpAndSettle();
          }
          await tester.pump();
        },
      );
    });

    testWidgets('CustomDrawer without onSelectTab pushes initial route', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final pushed = <RouteSettings>[];
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: '/start',
          onGenerateRoute: (settings) {
            if (settings.name == '/start') {
              return MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  drawer: const CustomDrawer(currentIndex: 1),
                  body: Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              );
            }
            pushed.add(settings);
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Initial')),
            );
          },
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mapa del Campus'));
      await tester.tap(find.text('Mapa del Campus'));
      await tester.pumpAndSettle();
      expect(pushed.last.name, AppRoutes.initial);
      expect(pushed.last.arguments, 0);
    });
  });

  group('SearchScreen', () {
    testWidgets('loads campuses, switches campus, handles error and retry', (
      tester,
    ) async {
      var failCampuses = true;
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == ApiEndpoints.campusList) {
          if (failCampuses) {
            return http.Response('err', 500);
          }
          return http.Response(
            jsonEncode([
              {
                'id': 'c-1',
                'name': 'Campus San Juan Pablo II',
                'shortName': 'SJP',
                'description': 'Principal',
                'latitude': -38.702,
                'longitude': -72.548,
              },
              {
                'id': 'c-2',
                'name': 'Campus Menchaca Lira',
                'shortName': 'ML',
                'description': 'Centro',
                'latitude': -38.736,
                'longitude': -72.598,
              },
            ]),
            200,
          );
        }
        if (path == ApiEndpoints.campusBuildingsList) {
          return http.Response(
            jsonEncode([
              {
                'id': 'b-1',
                'name': 'Edificio C',
                'campusId': 'c-1',
                'latitude': -38.702,
                'longitude': -72.548,
              },
            ]),
            200,
          );
        }
        if (path == ApiEndpoints.campusStructureLocationsPath) {
          return http.Response(
            jsonEncode([
              {
                'structureId': 's-1',
                'name': 'Sala C101',
                'type': 'Sala',
                'campusId': 'c-1',
                'buildingId': 'b-1',
                'floor': 1,
                'latitude': -38.702,
                'longitude': -72.548,
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final session = SessionController(storage: _MemTokenStorage());
      ApiClientProvider.reset(
        session: session,
        mockClient: mockClient,
        config: ApiConfig(baseUrl: 'http://localhost'),
      );
      await session.ready;

      final selectedCampus = ValueNotifier<Campus?>(null);
      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.professors: (_) => const Scaffold(body: Text('Profs')),
          },
          home: Scaffold(body: SearchScreen(selectedCampus: selectedCampus)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Reintentar'), findsOneWidget);

      failCampuses = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(selectedCampus.value?.id, 'c-1');

      await tester.tap(find.byIcon(Icons.location_city_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Campus Menchaca Lira'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(selectedCampus.value?.id, 'c-2');
    });

    testWidgets(
      'handles empty campuses and partial building/structure errors',
      (tester) async {
        var emptyCampuses = true;
        final mockClient = MockClient((request) async {
          final path = request.url.path;
          if (path == ApiEndpoints.campusList) {
            if (emptyCampuses) return http.Response('[]', 200);
            return http.Response(
              jsonEncode([
                {
                  'id': 'c-1',
                  'name': 'SJP',
                  'shortName': 'SJP',
                  'description': 'D',
                  'latitude': -38.7,
                  'longitude': -72.5,
                },
              ]),
              200,
            );
          }
          return http.Response('err', 500);
        });
        final session = SessionController(storage: _MemTokenStorage());
        ApiClientProvider.reset(
          session: session,
          mockClient: mockClient,
          config: ApiConfig(baseUrl: 'http://localhost'),
        );
        await session.ready;

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: SearchScreen())),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('No hay campus disponibles.'), findsOneWidget);

        emptyCampuses = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.text('Algunos datos no se pudieron cargar.'),
          findsOneWidget,
        );
      },
    );
  });

  group('ProfessorDetailScreen', () {
    testWidgets(
      'opens map with single/multiple locations and books consultation',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 'u-stu',
          role: 'Student',
          body: () async {
            final pushedTargets = <Object?>[];
            final prof = Professor(
              id: 'p-1',
              name: 'Dra. Ana',
              email: 'ana@uct.cl',
              department: 'Informática',
              office: 'Of. 201',
              structureRefId: 's-1',
              officeHours: [
                OfficeHour(
                  id: 'oh-1',
                  teacherRefId: 'p-1',
                  dayOfWeek: 1,
                  startTime: '10:00',
                  endTime: '11:00',
                  structureRefId: 's-2',
                ),
              ],
            );

            await tester.pumpWidget(
              MaterialApp(
                onGenerateRoute: (settings) {
                  if (settings.name == AppRoutes.mapLocation) {
                    pushedTargets.add(settings.arguments);
                    return MaterialPageRoute<void>(
                      builder: (ctx) => Scaffold(
                        body: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('MapPage'),
                        ),
                      ),
                    );
                  }
                  return null;
                },
                home: ProfessorDetailScreen(
                  professor: prof,
                  repository: _FakeScheduleRepository(),
                  locations: const {'s-1': 'Edificio C', 's-2': 'Sala C202'},
                  locationError: true,
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Dra. Ana'), findsOneWidget);
            expect(
              find.text(
                'No se pudieron cargar algunos lugares de atención. Vuelve al directorio y reintenta.',
              ),
              findsOneWidget,
            );

            await tester.drag(find.byType(ListView), const Offset(0, -400));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Ver en Mapa'));
            await tester.pumpAndSettle();
            expect(find.text('Elige un lugar de atención'), findsOneWidget);
            await tester.tap(find.text('Sala C202').last);
            await tester.pumpAndSettle();
            expect(pushedTargets.last, isA<CampusMapTarget>());
            await tester.tap(find.text('MapPage'));
            await tester.pumpAndSettle();

            await tester.tap(find.text('Agendar Cita'));
            await tester.pumpAndSettle();
            expect(find.byType(ConsultationBookingScreen), findsOneWidget);

            await tester.pump();
          },
        );
      },
    );

    testWidgets('handles empty hours and single location', (tester) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'u-stu',
        role: 'Student',
        body: () async {
          final pushedTargets = <Object?>[];
          final prof = Professor(
            id: 'p-2',
            name: 'Prof. Solo',
            email: 'solo@uct.cl',
            department: '',
            office: '',
            structureRefId: 's-1',
            officeHours: const [],
          );

          await tester.pumpWidget(
            MaterialApp(
              onGenerateRoute: (settings) {
                if (settings.name == AppRoutes.mapLocation) {
                  pushedTargets.add(settings.arguments);
                  return MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(body: Text('MapSingle')),
                  );
                }
                return null;
              },
              home: ProfessorDetailScreen(
                professor: prof,
                repository: _FakeScheduleRepository(),
                locations: const {'s-1': 'Edificio C'},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Este docente aún no tiene horarios registrados.'),
            findsOneWidget,
          );

          await tester.tap(find.text('Ver en Mapa'));
          await tester.pumpAndSettle();
          expect(find.text('MapSingle'), findsOneWidget);
          expect(pushedTargets, hasLength(1));
        },
      );
    });
  });

  group('ReportsRepositoryImpl & LostObjectsRepositoryImpl', () {
    test('delegates all calls through remote datasources', () async {
      const uuid = 'a1b2c3d4-e5f6-4a8b-9c0d-1e2f3a4b5c6d';
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST' && path == ApiEndpoints.incidentReports) {
          return http.Response(jsonEncode({'id': 'rep-1'}), 201);
        }
        if (request.method == 'GET' && path == ApiEndpoints.incidentReports) {
          return http.Response(
            jsonEncode({
              'items': [],
              'page': 1,
              'pageSize': 20,
              'totalCount': 0,
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            path == ApiEndpoints.incidentReportDetail('rep-1')) {
          return http.Response(
            jsonEncode({
              'id': 'rep-1',
              'structureRefId': uuid,
              'ticketType': 'Pending',
              'isActive': true,
              'reportedAt': '2026-01-01T10:00:00Z',
            }),
            200,
          );
        }
        if (request.method == 'PATCH' &&
            path == ApiEndpoints.incidentReportStatus('rep-1')) {
          return http.Response('', 204);
        }
        if (request.method == 'POST' &&
            path == ApiEndpoints.incidentLostObjects) {
          return http.Response(jsonEncode({'id': 'lo-1'}), 201);
        }
        if (request.method == 'GET' &&
            path == ApiEndpoints.incidentLostObjects) {
          return http.Response(
            jsonEncode({
              'items': [],
              'page': 1,
              'pageSize': 20,
              'totalCount': 0,
            }),
            200,
          );
        }
        if (request.method == 'PATCH' &&
            path == ApiEndpoints.incidentLostObjectStatus('lo-1')) {
          return http.Response('', 204);
        }
        return http.Response('Not found', 404);
      });

      final session = SessionController(storage: _MemTokenStorage());
      ApiClientProvider.reset(
        session: session,
        mockClient: mockClient,
        config: ApiConfig(baseUrl: 'http://localhost'),
      );
      await session.ready;

      final reportsRepo = ReportsRepositoryImpl(
        remoteDataSource: ReportsRemoteDataSource(),
      );
      final createdReport = await reportsRepo.createReport(
        const CreateReportDto(
          structureRefId: uuid,
          complaint: CreateComplaintDto(
            title: 'Fuga de agua',
            description: 'En el pasillo principal del primer piso',
          ),
        ),
      );
      expect(createdReport.id, 'rep-1');

      final reportsPage = await reportsRepo.getReports();
      expect(reportsPage.items, isEmpty);

      final report = await reportsRepo.getReportById('rep-1');
      expect(report.id, 'rep-1');

      await reportsRepo.updateReportStatus(
        'rep-1',
        status: TicketStatus.inProcess,
      );

      final lostRepo = LostObjectsRepositoryImpl(
        remoteDataSource: LostObjectsRemoteDataSource(),
      );
      final createdLost = await lostRepo.createLostObject(
        const CreateLostObjectDto(
          title: 'Llaves',
          description: 'Llavero azul encontrado',
          photoUrl: 'https://example.com/keys.png',
          structureId: uuid,
        ),
      );
      expect(createdLost.id, 'lo-1');

      final lostPage = await lostRepo.getLostObjects();
      expect(lostPage.items, isEmpty);

      await lostRepo.updateStatus('lo-1', LostObjectStatus.resolved);
    });
  });
}
