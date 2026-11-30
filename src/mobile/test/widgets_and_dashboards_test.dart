import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_exception.dart';
import 'package:uct_map/data/models/lost_object_dto.dart';
import 'package:uct_map/data/models/report_dto.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/dashboard_academic_content.dart';
import 'package:uct_map/domain/entities/lost_object.dart';
import 'package:uct_map/domain/entities/managed_user.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/ticket.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/identity_repository.dart';
import 'package:uct_map/domain/repositories/lost_objects_repository.dart';
import 'package:uct_map/domain/repositories/reports_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';
import 'package:uct_map/presentation/screens/home/admin_home_screen.dart';
import 'package:uct_map/presentation/screens/home/complaints_officer_home_screen.dart';
import 'package:uct_map/presentation/screens/home/objects_officer_home_screen.dart';
import 'package:uct_map/presentation/screens/home/student_home_screen.dart';
import 'package:uct_map/presentation/screens/home/teacher_home_screen.dart';
import 'package:uct_map/presentation/widgets/agenda_filters.dart';
import 'package:uct_map/presentation/widgets/meeting_actions.dart';
import 'package:uct_map/presentation/widgets/office_hour_card.dart';

class _MemTokenStorage implements TokenStorage {
  String? _tok;
  @override
  Future<void> clear() async => _tok = null;
  @override
  Future<String?> read() async => _tok;
  @override
  Future<void> save(String token) async => _tok = token;
}

Future<void> _signInAs({
  required String userId,
  required String role,
  http.Client? mockClient,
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
}

class _FakeScheduleRepo implements ScheduleRepository {
  List<ScheduleMeeting> meetings = [];
  List<OfficeHour> hours = [];
  bool updateResult = true;
  Object? updateError;
  Object? meetingsError;

  @override
  Future<List<ScheduleMeeting>> getMyMeetings({
    DateTime? from,
    DateTime? to,
  }) async {
    if (meetingsError != null) throw meetingsError!;
    return meetings;
  }

  @override
  Future<List<OfficeHour>> getOfficeHours(String teacherId) async => hours;

  @override
  Future<bool> updateMeetingStatus(
    String meetingId,
    MeetingStatus status,
  ) async {
    if (updateError != null) throw updateError!;
    return updateResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeIdentityRepo implements IdentityRepository {
  List<ManagedUser> users = [];
  bool throwErr = false;

  @override
  Future<List<ManagedUser>> getUsers() async {
    if (throwErr) throw Exception('err');
    return users;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReportsRepo implements ReportsRepository {
  PaginatedReportsResponse? response;
  bool throwErr = false;

  @override
  Future<PaginatedReportsResponse> getReports({
    ReportFilterParams? filter,
  }) async {
    if (throwErr) throw Exception('err');
    return response!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLostObjectsRepo implements LostObjectsRepository {
  PaginatedLostObjectsResponse? response;
  bool throwErr = false;

  @override
  Future<PaginatedLostObjectsResponse> getLostObjects({
    LostObjectFilterParams? filter,
  }) async {
    if (throwErr) throw Exception('err');
    return response!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _withSignedInUser({
  required WidgetTester tester,
  required String userId,
  required String role,
  http.Client? mockClient,
  required Future<void> Function() body,
}) async {
  await _signInAs(userId: userId, role: role, mockClient: mockClient);
  try {
    await body();
  } finally {
    await ApiClientProvider.session.signOut();
    await tester.pump();
  }
}

void main() {
  tearDown(() {
    ApiClientProvider.reset();
  });

  group('Shared Schedule Widgets', () {
    testWidgets('OfficeHourCard renderiza en layout ancho y angosto', (
      tester,
    ) async {
      const hour = OfficeHour(
        id: 'oh1',
        teacherRefId: 't1',
        structureRefId: 'str-1',
        dayOfWeek: 1,
        startTime: '09:00',
        endTime: '10:30',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: OfficeHourCard(hour: hour, location: 'Oficina 204'),
            ),
          ),
        ),
      );
      expect(find.text('Lunes'), findsOneWidget);
      expect(find.text('09:00 – 10:30'), findsOneWidget);
      expect(find.text('Oficina 204'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 250, child: OfficeHourCard(hour: hour)),
          ),
        ),
      );
      expect(find.text('Estructura: str-1'), findsOneWidget);
    });

    testWidgets('AgendaFilters muestra rango y permite cambiar estado', (
      tester,
    ) async {
      MeetingStatus? selectedStatus;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgendaFilters(
              from: DateTime(2026, 11, 10),
              to: DateTime(2026, 11, 17),
              status: null,
              onRangeChanged: (_) {},
              onStatusChanged: (val) => selectedStatus = val,
            ),
          ),
        ),
      );

      expect(find.text('10/11/2026 – 16/11/2026'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<MeetingStatus>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmada').last);
      await tester.pumpAndSettle();
      expect(selectedStatus, MeetingStatus.confirmed);
    });

    testWidgets(
      'MeetingActions confirma cita como profesor y maneja cancelación/errores',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 't1',
          role: 'Teacher',
          body: () async {
            final repo = _FakeScheduleRepo();
            var changedCount = 0;
            final meeting = ScheduleMeeting(
              id: 'm1',
              teacherRefId: 't1',
              studentRefId: 's1',
              structureRefId: 'str-1',
              scheduledAt: DateTime.now().add(const Duration(days: 1)),
              status: MeetingStatus.pending,
            );

            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: MeetingActions(
                    meeting: meeting,
                    repository: repo,
                    onChanged: () => changedCount++,
                  ),
                ),
              ),
            );

            await tester.tap(find.text('Acciones'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Confirmar cita'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(changedCount, 1);

            // Cancelar con diálogo
            await tester.tap(find.text('Acciones'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await tester.tap(find.text('Cancelar cita'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              find.text('La cita dejará de estar activa. ¿Deseas cancelarla?'),
              findsOneWidget,
            );
            await tester.tap(
              find.widgetWithText(FilledButton, 'Cancelar cita'),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(changedCount, 2);

            // Error 409
            ScaffoldMessenger.of(tester.element(find.byType(MeetingActions)))
                .clearSnackBars();
            repo.updateError = const ConflictException('conflict');
            await tester.tap(find.text('Acciones'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await tester.tap(find.text('Confirmar cita'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              find.text(
                'La cita cambió. Actualizamos su estado; revisa antes de intentar otra acción.',
              ),
              findsOneWidget,
            );
          },
        );
      },
    );
  });

  group('Management Home Screens', () {
    testWidgets('AdminHomeScreen muestra resumen', (tester) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'admin-1',
        role: 'Admin',
        body: () async {
          final repo = _FakeIdentityRepo()
            ..users = const [
              ManagedUser(
                id: '1',
                name: 'A',
                email: 'a@uct.cl',
                role: 'Estudiante',
                isSuspended: false,
              ),
              ManagedUser(
                id: '2',
                name: 'B',
                email: 'b@uct.cl',
                role: 'Estudiante',
                isSuspended: true,
              ),
            ];

          await tester.pumpWidget(
            MaterialApp(
              routes: {
                '/manage-users': (_) =>
                    const Scaffold(body: Text('ManageUsersPage')),
              },
              home: Scaffold(body: AdminHomeScreen(repository: repo)),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Administración de usuarios'), findsOneWidget);
          expect(find.text('2 cuentas registradas'), findsOneWidget);
          expect(find.text('Activas: 1'), findsOneWidget);
          expect(find.text('Suspendidas: 1'), findsOneWidget);
        },
      );
    });

    testWidgets('AdminHomeScreen maneja error y Reintentar', (tester) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'admin-1',
        role: 'Admin',
        body: () async {
          final repo = _FakeIdentityRepo()..throwErr = true;

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(body: AdminHomeScreen(repository: repo)),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('No se pudo cargar el resumen de usuarios.'),
            findsOneWidget,
          );

          repo.throwErr = false;
          repo.users = const [
            ManagedUser(
              id: '1',
              name: 'A',
              email: 'a@uct.cl',
              role: 'Estudiante',
              isSuspended: false,
            ),
          ];
          await tester.tap(find.text('Reintentar'));
          await tester.pumpAndSettle();
          expect(find.text('1 cuentas registradas'), findsOneWidget);
        },
      );
    });

    testWidgets('ComplaintsOfficerHomeScreen muestra resumen y maneja error', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'co-1',
        role: 'ComplaintsOfficer',
        body: () async {
          final repo = _FakeReportsRepo()
            ..response = PaginatedReportsResponse(
              items: [
                Ticket(
                  id: 't1',
                  structureRefId: 'str-1',
                  ticketType: TicketStatus.pending,
                  isActive: true,
                  reportedAt: DateTime(2026, 11, 10),
                  complaintDetails: const ComplaintDetails(
                    title: 'Fuga de agua',
                    description: 'Baño piso 1',
                    status: ComplaintStatus.claim,
                  ),
                ),
              ],
              totalCount: 1,
              page: 1,
              pageSize: 3,
              totalPages: 1,
            );

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ComplaintsOfficerHomeScreen(repository: repo),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Incidentes del campus'), findsOneWidget);
          expect(find.text('Fuga de agua'), findsOneWidget);

          repo.throwErr = true;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ComplaintsOfficerHomeScreen(
                  repository: repo,
                  key: UniqueKey(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('No se pudo cargar el resumen de incidentes.'),
            findsOneWidget,
          );
        },
      );
    });

    testWidgets('ObjectsOfficerHomeScreen muestra resumen y maneja error', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 'oo-1',
        role: 'ObjectsOfficer',
        body: () async {
          final repo = _FakeLostObjectsRepo()
            ..response = const PaginatedLostObjectsResponse(
              items: [
                LostObject(
                  id: 'o1',
                  title: 'Billetera café',
                  description: 'Encontrada en casino',
                  status: LostObjectStatus.pending,
                  photoUrl: 'https://example.com/p.jpg',
                  structureId: 'str-1',
                ),
              ],
              totalCount: 1,
              page: 1,
              pageSize: 3,
              totalPages: 1,
            );

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(body: ObjectsOfficerHomeScreen(repository: repo)),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Objetos perdidos'), findsOneWidget);
          expect(find.text('Billetera café'), findsOneWidget);

          repo.throwErr = true;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ObjectsOfficerHomeScreen(
                  repository: repo,
                  key: UniqueKey(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('No se pudo cargar el resumen de objetos.'),
            findsOneWidget,
          );
        },
      );
    });
  });

  group('StudentHomeScreen & TeacherHomeScreen', () {
    testWidgets(
      'StudentHomeScreen muestra próxima cita y contenido académico',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 's1',
          role: 'Student',
          mockClient: MockClient((req) async {
            if (req.url.path == '/api/identity') {
              return http.Response(
                jsonEncode([
                  {
                    'userId': 't1',
                    'name': 'Prof. García',
                    'email': 'g@uct.cl',
                    'role': 'Profesor',
                    'isSuspended': false,
                  },
                ]),
                200,
              );
            }
            if (req.url.path.startsWith('/api/campus/structures/')) {
              return http.Response(
                jsonEncode({
                  'id': 'str-1',
                  'campusId': 'c1',
                  'categoryId': 'cat1',
                  'name': 'Edificio Central',
                  'latitude': -38.7,
                  'longitude': -72.6,
                }),
                200,
              );
            }
            return http.Response('[]', 200);
          }),
          body: () async {
            final repo = _FakeScheduleRepo()
              ..meetings = [
                ScheduleMeeting(
                  id: 'm1',
                  teacherRefId: 't1',
                  studentRefId: 's1',
                  structureRefId: 'str-1',
                  scheduledAt: DateTime.now().add(const Duration(hours: 2)),
                  status: MeetingStatus.confirmed,
                ),
              ];

            final academic = DashboardAcademicContent(
              userId: 's1',
              classes: [
                DashboardClass(
                  title: 'Cálculo II',
                  location: 'Sala A-101',
                  startsAt: DateTime.now().add(const Duration(hours: 1)),
                  endsAt: DateTime.now().add(const Duration(hours: 2)),
                ),
              ],
              notices: [
                DashboardNotice(
                  title: 'Suspensión',
                  message: 'Sin clases el viernes',
                ),
              ],
            );

            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: StudentHomeScreen(
                    repository: repo,
                    academicContent: academic,
                    embedded: true,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Prof. García'), findsOneWidget);
            expect(find.text('Edificio Central'), findsOneWidget);
            expect(find.text('Cálculo II'), findsOneWidget);
            expect(find.text('Suspensión'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'TeacherHomeScreen muestra estado vacío y error con Reintentar',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 't1',
          role: 'Teacher',
          mockClient: MockClient((_) async => http.Response('[]', 200)),
          body: () async {
            final repo = _FakeScheduleRepo()..meetingsError = Exception('fail');

            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: TeacherHomeScreen(repository: repo, embedded: true),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Reintentar'), findsOneWidget);

            repo.meetingsError = null;
            repo.meetings = [];
            await tester.tap(find.text('Reintentar'));
            await tester.pumpAndSettle();
            expect(
              find.text(
                'No tienes consultas próximas. Revisa tu agenda y tus bloques de atención.',
              ),
              findsOneWidget,
            );
          },
        );
      },
    );
  });
}
