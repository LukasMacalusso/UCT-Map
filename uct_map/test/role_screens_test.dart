import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/managed_user.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/structure.dart';
import 'package:uct_map/domain/entities/teacher_workload.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/campus_repository.dart';
import 'package:uct_map/domain/repositories/identity_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';
import 'package:uct_map/presentation/screens/roles/admin_users_screen.dart';
import 'package:uct_map/presentation/screens/roles/student_meetings_screen.dart';
import 'package:uct_map/presentation/screens/roles/teacher_schedule_screen.dart';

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
  required Future<void> Function() body,
}) async {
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
  try {
    await body();
  } finally {
    await ApiClientProvider.session.signOut();
    await tester.pump();
  }
}

class _FakeScheduleRepo implements ScheduleRepository {
  TeacherWorkload? workload;
  List<ScheduleMeeting> meetings = [];
  Object? error;

  @override
  Future<TeacherWorkload> getMyWorkload({DateTime? from, DateTime? to}) async {
    if (error != null) throw error!;
    return workload!;
  }

  @override
  Future<List<ScheduleMeeting>> getMyMeetings({
    DateTime? from,
    DateTime? to,
  }) async {
    if (error != null) throw error!;
    return meetings;
  }

  @override
  Future<bool> updateMeetingStatus(
    String meetingId,
    MeetingStatus status,
  ) async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeIdentityRepo implements IdentityRepository {
  List<ManagedUser> users = [];
  Object? error;
  String? lastReplacedRole;
  bool? lastSuspended;

  @override
  Future<List<ManagedUser>> getUsers() async {
    if (error != null) throw error!;
    return users;
  }

  @override
  Future<void> replaceRole(String userId, String role) async {
    lastReplacedRole = role;
  }

  @override
  Future<void> setSuspended(String userId, bool suspended) async {
    lastSuspended = suspended;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusRepo implements CampusRepository {
  @override
  Future<Structure> getStructureById(String id) async => Structure(
    id: id,
    campusId: 'c1',
    categoryId: 'cat1',
    name: 'Oficina 302',
    latitude: -38.7,
    longitude: -72.6,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(() => ApiClientProvider.reset());

  group('Role Screens', () {
    testWidgets(
      'TeacherScheduleScreen muestra carga, horas, citas y maneja error/reintento',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 't1',
          role: 'Teacher',
          body: () async {
            final now = DateTime.now();
            final scheduleRepo = _FakeScheduleRepo()..error = Exception('fail');
            final identityRepo = _FakeIdentityRepo()
              ..users = const [
                ManagedUser(
                  id: 's1',
                  name: 'Carlos Pérez',
                  email: 'c@uct.cl',
                  role: 'Student',
                  isSuspended: false,
                ),
              ];
            final campusRepo = _FakeCampusRepo();

            await tester.pumpWidget(
              MaterialApp(
                home: TeacherScheduleScreen(
                  repository: scheduleRepo,
                  identityRepository: identityRepo,
                  campusRepository: campusRepo,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              find.text('No se pudo cargar la agenda. Reintentar'),
              findsOneWidget,
            );

            scheduleRepo.error = null;
            scheduleRepo.workload = TeacherWorkload(
              teacherRefId: 't1',
              from: now,
              to: now.add(const Duration(days: 7)),
              weeklyOfficeHourMinutes: 90,
              meetingCount: 1,
              officeHours: const [
                OfficeHour(
                  id: 'oh1',
                  teacherRefId: 't1',
                  structureRefId: 'str-1',
                  dayOfWeek: 1,
                  startTime: '09:00',
                  endTime: '10:30',
                ),
              ],
              meetings: [
                ScheduleMeeting(
                  id: 'm1',
                  teacherRefId: 't1',
                  studentRefId: 's1',
                  structureRefId: 'str-1',
                  scheduledAt: now.add(const Duration(days: 1)),
                  status: MeetingStatus.pending,
                ),
              ],
            );

            await tester.tap(
              find.text('No se pudo cargar la agenda. Reintentar'),
            );
            await tester.pumpAndSettle();

            expect(find.text('Atención semanal'), findsOneWidget);
            expect(find.text('Estudiante: Carlos Pérez'), findsOneWidget);
            await tester.scrollUntilVisible(
              find.text('Horario de atención'),
              200,
            );
            await tester.tap(find.text('Horario de atención'));
            await tester.pumpAndSettle();
            expect(find.text('09:00 – 10:30'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'StudentMeetingsScreen muestra citas, filtra por estado y maneja error',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 's1',
          role: 'Student',
          body: () async {
            final now = DateTime.now();
            final scheduleRepo = _FakeScheduleRepo()..error = Exception('fail');
            final identityRepo = _FakeIdentityRepo()
              ..users = const [
                ManagedUser(
                  id: 't1',
                  name: 'Prof. Torres',
                  email: 't@uct.cl',
                  role: 'Teacher',
                  isSuspended: false,
                ),
              ];
            final campusRepo = _FakeCampusRepo();

            await tester.pumpWidget(
              MaterialApp(
                home: StudentMeetingsScreen(
                  repository: scheduleRepo,
                  identityRepository: identityRepo,
                  campusRepository: campusRepo,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Reintentar'), findsOneWidget);

            scheduleRepo.error = null;
            scheduleRepo.meetings = [
              ScheduleMeeting(
                id: 'm1',
                teacherRefId: 't1',
                studentRefId: 's1',
                structureRefId: 'str-1',
                scheduledAt: now.add(const Duration(days: 1)),
                status: MeetingStatus.confirmed,
              ),
            ];

            await tester.tap(find.text('Reintentar'));
            await tester.pumpAndSettle();

            expect(find.text('Prof. Torres'), findsOneWidget);
            expect(find.text('Oficina 302'), findsOneWidget);

            // Filtrar por Cancelada -> lista vacía filtrada
            await tester.tap(
              find.byType(DropdownButtonFormField<MeetingStatus>),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('Cancelada').last);
            await tester.pumpAndSettle();
            expect(find.text('Prof. Torres'), findsNothing);
          },
        );
      },
    );

    testWidgets(
      'AdminUsersScreen lista usuarios, cambia rol y suspende con confirmación',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 'admin-1',
          role: 'Admin',
          body: () async {
            final identityRepo = _FakeIdentityRepo()
              ..users = const [
                ManagedUser(
                  id: 'u-2',
                  name: 'María López',
                  email: 'maria@uct.cl',
                  role: 'Student',
                  isSuspended: false,
                ),
              ];

            await tester.pumpWidget(
              MaterialApp(home: AdminUsersScreen(repository: identityRepo)),
            );
            await tester.pumpAndSettle();

            expect(find.text('María López'), findsOneWidget);
            expect(find.text('maria@uct.cl'), findsOneWidget);

            // Suspender usuario
            await tester.tap(find.text('Suspender'));
            await tester.pumpAndSettle();
            expect(find.text('Confirmar cambio'), findsOneWidget);
            await tester.tap(find.text('Confirmar'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(identityRepo.lastSuspended, isTrue);

            // Cambiar rol
            await tester.tap(find.byType(DropdownButton<String>).first);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Teacher').last);
            await tester.pumpAndSettle();
            expect(
              find.text('Asignar únicamente Teacher a maria@uct.cl?'),
              findsOneWidget,
            );
            await tester.tap(find.text('Confirmar'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(identityRepo.lastReplacedRole, 'Teacher');
          },
        );
      },
    );
  });
}
