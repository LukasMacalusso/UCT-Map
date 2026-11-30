import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/navigation/app_routes.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_config.dart';
import 'package:uct_map/core/network/api_exception.dart';
import 'package:uct_map/data/datasources/incident_remote_ds.dart';
import 'package:uct_map/data/datasources/schedule_remote_ds.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/campus_map_target.dart';
import 'package:uct_map/domain/entities/lost_item.dart';
import 'package:uct_map/domain/entities/report.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/presentation/navigation/main_navigation_screen.dart';
import 'package:uct_map/presentation/screens/login/session_required_view.dart';

class _MemTokenStorage implements TokenStorage {
  String? _tok;
  @override
  Future<void> clear() async => _tok = null;
  @override
  Future<String?> read() async => _tok;
  @override
  Future<void> save(String token) async => _tok = token;
}

Future<void> _signInAs({required String userId, required String role}) async {
  final session = SessionController(storage: _MemTokenStorage());
  ApiClientProvider.reset(session: session);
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
}

void main() {
  final config = ApiConfig(
    baseUrl: 'http://localhost:5000',
    timeout: const Duration(milliseconds: 50),
  );

  setUp(() {
    ApiClientProvider.reset(
      session: SessionController(storage: _MemTokenStorage()),
    );
  });

  tearDown(() async {
    await ApiClientProvider.session.signOut();
    ApiClientProvider.reset(
      session: SessionController(storage: _MemTokenStorage()),
    );
  });

  group('IncidentRemoteDataSource', () {
    test('getLostItems, createLostItem, getReports y createReport con 200/201 y fallbacks', () async {
      final mock = MockClient((req) async {
        if (req.method == 'GET' && req.url.path == '/api/incident/lost-items') {
          return http.Response(
            jsonEncode([
              {
                'id': 'li-1',
                'ticketNumber': 'T-1',
                'title': 'Mochila',
                'description': 'Negra',
                'category': 'Objetos',
                'campus': 'San Francisco',
                'building': 'Edificio A',
                'reportedBy': 'u1',
                'reportedAt': '2026-11-10T10:00:00Z',
                'currentStatus': 'publicado',
                'statusHistory': [],
              },
            ]),
            200,
          );
        }
        if (req.method == 'POST' &&
            req.url.path == '/api/incident/lost-items') {
          return http.Response(req.body, 201);
        }
        if (req.method == 'GET' && req.url.path == '/api/incident/reports') {
          return http.Response(
            jsonEncode([
              {
                'id': 'r-1',
                'title': 'Luz',
                'description': 'Quemada',
                'location': 'Piso 1',
                'campus': 'San Francisco',
                'reportedBy': 'u1',
                'reportedAt': '2026-11-10T10:00:00Z',
                'currentStatus': 'reportado',
                'statusHistory': [],
              },
            ]),
            200,
          );
        }
        if (req.method == 'POST' && req.url.path == '/api/incident/reports') {
          return http.Response(req.body, 201);
        }
        return http.Response('err', 500);
      });

      final ds = IncidentRemoteDataSource(client: mock, config: config);
      final items = await ds.getLostItems(campus: 'San Francisco');
      expect(items.single.id, 'li-1');

      final createdItem = await ds.createLostItem(items.single);
      expect(createdItem.title, 'Mochila');

      final reports = await ds.getReports(campus: 'San Francisco');
      expect(reports.single.id, 'r-1');

      final createdReport = await ds.createReport(reports.single);
      expect(createdReport.title, 'Luz');

      // ClientException fallbacks
      final offlineDs = IncidentRemoteDataSource(
        client: MockClient((_) async => throw http.ClientException('offline')),
        config: config,
      );
      expect(await offlineDs.getLostItems(), isNotEmpty);
      expect(await offlineDs.createLostItem(items.single), isA<LostItem>());
      expect(await offlineDs.getReports(), isNotEmpty);
      expect(await offlineDs.createReport(reports.single), isA<Report>());
    });
  });

  group('ScheduleRemoteDataSource', () {
    test('getProfessors, getBusyIntervals, getMyMeetings, getMyWorkload, createMeeting y updateMeetingStatus', () async {
      await _signInAs(userId: 't1', role: 'Teacher');

      var patched = false;
      final mock = MockClient((req) async {
        final p = req.url.path;
        if (p == '/api/identity') {
          return http.Response(
            jsonEncode([
              {
                'userId': 't1',
                'name': 'Prof. Uno',
                'email': 'uno@uct.cl',
                'role': 'Teacher',
                'isSuspended': false,
              },
            ]),
            200,
          );
        }
        if (p == '/api/schedule/professors/t1/office-hours' ||
            p == '/api/schedule/office-hours') {
          return http.Response(
            jsonEncode([
              {
                'id': 'oh1',
                'teacherRefId': 't1',
                'structureRefId': 'str-1',
                'dayOfWeek': 'Monday',
                'startTime': '09:00',
                'endTime': '10:00',
              },
            ]),
            200,
          );
        }
        if (p == '/api/schedule/students/t1/meetings') {
          return http.Response(
            jsonEncode({
              'studentRefId': 't1',
              'meetings': [
                {
                  'id': 'm1',
                  'teacherRefId': 't1',
                  'studentRefId': 't1',
                  'structureRefId': 'str-1',
                  'scheduledAt': '2026-11-16T10:00:00Z',
                  'durationMinutes': 30,
                  'status': 'Pending',
                },
              ],
            }),
            200,
          );
        }
        if (p == '/api/schedule/meetings' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 'm1',
                'teacherRefId': 't1',
                'studentRefId': 's1',
                'structureRefId': 'str-1',
                'scheduledAt': '2026-11-16T10:00:00Z',
                'durationMinutes': 30,
                'status': 'Pending',
              },
            ]),
            200,
          );
        }
        if (p == '/api/schedule/meetings' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 'm2',
              'teacherRefId': 't1',
              'studentRefId': 's1',
              'structureRefId': 'str-1',
              'scheduledAt': '2026-11-16T11:00:00Z',
              'durationMinutes': 30,
              'status': 'Pending',
            }),
            201,
          );
        }
        if (p == '/api/schedule/teachers/t1/workload') {
          return http.Response(
            jsonEncode({
              'teacherRefId': 't1',
              'from': DateTime(2026, 11, 10).toUtc().toIso8601String(),
              'to': DateTime(2026, 11, 17).toUtc().toIso8601String(),
              'weeklyOfficeHourMinutes': 60,
              'meetingCount': 1,
              'officeHours': [
                {
                  'id': 'oh1',
                  'teacherRefId': 't1',
                  'dayOfWeek': 'Monday',
                  'startTime': '09:00',
                  'endTime': '10:00',
                },
              ],
              'meetings': [
                {
                  'id': 'm1',
                  'teacherRefId': 't1',
                  'studentRefId': 's1',
                  'structureRefId': 'str-1',
                  'scheduledAt': '2026-11-16T10:00:00Z',
                  'durationMinutes': 30,
                  'status': 'Pending',
                },
              ],
            }),
            200,
          );
        }
        if ((p == '/api/schedule/meetings/m1/status' ||
                p == '/api/schedule/meetings/m1') &&
            req.method == 'PATCH') {
          patched = true;
          return http.Response(
            jsonEncode({
              'id': 'm1',
              'teacherRefId': 't1',
              'studentRefId': 's1',
              'structureRefId': 'str-1',
              'scheduledAt': '2026-11-16T10:00:00Z',
              'durationMinutes': 30,
              'status': 'Confirmed',
            }),
            200,
          );
        }
        if (p == '/api/schedule/meetings/m1' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'id': 'm1',
              'teacherRefId': 't1',
              'studentRefId': 's1',
              'structureRefId': 'str-1',
              'scheduledAt': '2026-11-16T10:00:00Z',
              'durationMinutes': 30,
              'status': patched ? 'Confirmed' : 'Pending',
            }),
            200,
          );
        }
        return http.Response('Not found: $p', 404);
      });

      final ds = ScheduleRemoteDataSource(client: mock, config: config);

      final profs = await ds.getProfessors();
      expect(profs.single.id, 't1');

      final busy = await ds.getBusyIntervals(
        teacherId: 't1',
        date: DateTime(2026, 11, 16),
      );
      expect(busy.length, 2);

      final meetings = await ds.getMyMeetings();
      expect(meetings.single.id, 'm1');

      final workload = await ds.getMyWorkload(
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 17),
      );
      expect(workload.meetingCount, 1);

      final created = await ds.createMeeting(
        teacherRefId: 't1',
        studentRefId: 's1',
        structureRefId: 'str-1',
        scheduledAt: DateTime(2026, 11, 16, 11, 0),
      );
      expect(created.id, 'm2');

      final updated = await ds.updateMeetingStatus(
        'm1',
        MeetingStatus.confirmed,
      );
      expect(updated, isTrue);

      final offlineDs = ScheduleRemoteDataSource(
        client: MockClient((_) async => throw http.ClientException('down')),
        config: config,
      );
      await expectLater(
        offlineDs.getMyMeetings(),
        throwsA(isA<NetworkException>()),
      );
    });
  });

  group('AppRoutes extra routes', () {
    testWidgets('resuelve rutas protegidas, parámetros y ruta desconocida', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final ctx = tester.element(find.byType(SizedBox));

      for (final name in [
        AppRoutes.manageUsers,
        AppRoutes.manageReports,
        AppRoutes.manageObjects,
        AppRoutes.createTicket,
        AppRoutes.createLostObject,
        AppRoutes.myMeetings,
        AppRoutes.teacherSchedule,
        AppRoutes.professors,
      ]) {
        final route = AppRoutes.onGenerateRoute(
          RouteSettings(name: name),
        ) as MaterialPageRoute;
        expect(route.builder(ctx), isA<Widget>());
      }

      final ticketDetail = AppRoutes.onGenerateRoute(
        const RouteSettings(name: AppRoutes.ticketDetail, arguments: 't-1'),
      ) as MaterialPageRoute;
      expect(ticketDetail.builder(ctx), isA<SessionRequiredView>());

      final mapLoc = AppRoutes.onGenerateRoute(
        const RouteSettings(
          name: AppRoutes.mapLocation,
          arguments: CampusMapTarget.structure('s1'),
        ),
      ) as MaterialPageRoute;
      expect(mapLoc.builder(ctx), isA<Widget>());

      final unknown = AppRoutes.onGenerateRoute(
        const RouteSettings(name: '/ruta-inexistente'),
      ) as MaterialPageRoute;
      expect(unknown.builder(ctx), isA<MainNavigationScreen>());
    });
  });
}
