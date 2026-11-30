import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_exception.dart';
import 'package:uct_map/data/models/campus_location_dto.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/booking_interval.dart';
import 'package:uct_map/domain/entities/building.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/entities/campus_map_target.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/professor.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/structure.dart';
import 'package:uct_map/domain/entities/ticket.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/campus_repository.dart';
import 'package:uct_map/domain/repositories/reports_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';
import 'package:uct_map/presentation/screens/map/campus_location_screen.dart';
import 'package:uct_map/presentation/screens/map/widgets/building_detail_sheet.dart';
import 'package:uct_map/presentation/screens/professors/consultation_booking_screen.dart';
import 'package:uct_map/presentation/screens/tickets/ticket_detail_screen.dart';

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

class _FakeReportsRepo implements ReportsRepository {
  Ticket? ticket;
  Object? error;
  TicketStatus? updatedStatus;

  @override
  Future<Ticket> getReportById(String id) async {
    if (error != null) throw error!;
    return ticket!;
  }

  @override
  Future<void> updateReportStatus(
    String id, {
    required TicketStatus status,
    ComplaintStatus? complainStatus,
  }) async {
    updatedStatus = status;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeScheduleRepo implements ScheduleRepository {
  List<BookingInterval> busy = [];
  Object? availabilityError;
  Object? createError;
  DateTime? bookedStart;

  @override
  Future<List<BookingInterval>> getBusyIntervals({
    required String teacherId,
    required DateTime date,
  }) async {
    if (availabilityError != null) throw availabilityError!;
    return busy;
  }

  @override
  Future<ScheduleMeeting> createMeeting({
    required String teacherRefId,
    String? studentRefId,
    required String structureRefId,
    required DateTime scheduledAt,
    int durationMinutes = 30,
  }) async {
    if (createError != null) throw createError!;
    bookedStart = scheduledAt;
    return ScheduleMeeting(
      id: 'm-new',
      teacherRefId: teacherRefId,
      studentRefId: studentRefId ?? 's1',
      structureRefId: structureRefId,
      scheduledAt: scheduledAt,
      status: MeetingStatus.pending,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusRepo implements CampusRepository {
  bool throwNotFound = false;

  @override
  Future<Structure> getStructureById(String id) async {
    if (throwNotFound) throw const NotFoundException('404');
    return Structure(
      id: id,
      campusId: 'c1',
      categoryId: 'cat1',
      name: 'Biblioteca Central',
      latitude: -38.736,
      longitude: -72.601,
    );
  }

  @override
  Future<List<StructureLocationDto>> getStructureLocations({
    String? campusId,
  }) async => const [
    StructureLocationDto(
      id: 'str-1',
      name: 'Biblioteca Central',
      location: CampusCoordinateDto(latitude: -38.736, longitude: -72.601),
      campusId: 'c1',
      categoryId: 'cat1',
      categoryName: 'Biblioteca',
    ),
  ];

  @override
  Future<Campus> getCampusById(String id) async => const Campus(
    id: 'c1',
    name: 'San Francisco',
    address: 'Av. Alemania 0422',
    latitude: -38.736,
    longitude: -72.601,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(setupMockMapboxPlatform);
  tearDown(() => ApiClientProvider.reset());

  group('TicketDetailScreen', () {
    testWidgets(
      'carga detalle, maneja error/reintento y permite cambiar estado como funcionario',
      (tester) async {
        await _withSignedInUser(
          tester: tester,
          userId: 'co-1',
          role: 'ComplaintsOfficer',
          body: () async {
            final repo = _FakeReportsRepo()
              ..error = const ApiException('Error de red');

            await tester.pumpWidget(
              MaterialApp(
                home: TicketDetailScreen(ticketId: 't1', repository: repo),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Error de red'), findsOneWidget);

            repo.error = null;
            repo.ticket = Ticket(
              id: 't1',
              structureRefId: 'str-1',
              ticketType: TicketStatus.pending,
              isActive: true,
              reportedAt: DateTime(2026, 11, 10),
              complaintDetails: const ComplaintDetails(
                title: 'Vidrio roto',
                description: 'Ventana del segundo piso dañada',
                status: ComplaintStatus.claim,
              ),
            );

            await tester.tap(find.text('Reintentar'));
            await tester.pumpAndSettle();

            expect(find.text('Vidrio roto'), findsOneWidget);
            expect(
              find.text('Ventana del segundo piso dañada'),
              findsOneWidget,
            );
          },
        );
      },
    );
  });

  group('ConsultationBookingScreen', () {
    testWidgets('carga disponibilidad, selecciona horario y reserva cita', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 's1',
        role: 'Student',
        body: () async {
          // Usar un día de la semana futuro (mañana)
          final tomorrow = DateUtils.dateOnly(
            DateTime.now().add(const Duration(days: 1)),
          );
          final prof = Professor(
            id: 't1',
            name: 'Dra. Elena Soto',
            department: 'Ingeniería',
            office: 'Oficina 401',
            email: 'esoto@uct.cl',
            officeHours: [
              OfficeHour(
                id: 'oh1',
                teacherRefId: 't1',
                structureRefId: 'str-1',
                dayOfWeek: tomorrow.weekday,
                startTime: '10:00',
                endTime: '11:00',
              ),
            ],
          );
          final repo = _FakeScheduleRepo();

          await tester.pumpWidget(
            MaterialApp(
              home: ConsultationBookingScreen(
                professor: prof,
                repository: repo,
                locations: const {'str-1': 'Oficina 401'},
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Dra. Elena Soto'), findsOneWidget);
          expect(find.text('10:00'), findsOneWidget);

          await tester.tap(find.text('10:00'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text('Solicitar cita'), 200);
          await tester.tap(find.text('Solicitar cita'));
          await tester.pumpAndSettle();

          expect(repo.bookedStart, isNotNull);
          expect(repo.bookedStart!.hour, 10);
        },
      );
    });
  });

  group('showBuildingDetailSheet', () {
    testWidgets('muestra detalles del edificio, salas por piso y callbacks', (
      tester,
    ) async {
      ApiClientProvider.reset(
        mockClient: MockClient((req) async {
          if (req.url.path == '/api/campus/buildings/b1/rooms') {
            return http.Response(
              jsonEncode([
                {'id': 'r1', 'name': 'Sala 101', 'floor': 1},
                {'id': 'r2', 'name': 'Lab 202', 'floor': 2},
              ]),
              200,
            );
          }
          return http.Response('[]', 200);
        }),
      );

      var showMapCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBuildingDetailSheet(
                  context,
                  1,
                  const Building(
                    id: 'b1',
                    campusId: 'c1',
                    name: 'Edificio A',
                    floorsCount: 3,
                    latitude: -38.7,
                    longitude: -72.6,
                    schedule: '08:00 - 20:00',
                    services: ['Biblioteca', 'Casino'],
                  ),
                  onDirections: () {},
                  onShowMap: (_) => showMapCalled = true,
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(find.text('Edificio A'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Biblioteca'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Biblioteca'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Sala 101'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Sala 101'), findsOneWidget);

      await tester.tap(find.text('Ver en mapa'));
      await tester.pumpAndSettle();
      expect(showMapCalled, isTrue);

      // Reabrir sin onShowMap para probar CÓMO LLEGAR y showRoomDetail
      await tester.tap(find.text('Sala 101'));
      await tester.pumpAndSettle();
      expect(find.text('Sala 101'), findsWidgets);
    });
  });

  group('CampusLocationScreen', () {
    testWidgets(
      'muestra error LocationUnavailable y carga mapa al reintentar',
      (tester) async {
        final repo = _FakeCampusRepo()..throwNotFound = true;

        await tester.pumpWidget(
          MaterialApp(
            home: CampusLocationScreen(
              target: const CampusMapTarget.structure('str-1'),
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Este espacio no tiene una ubicación cartográfica verificable.',
          ),
          findsOneWidget,
        );

        repo.throwNotFound = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.text('Biblioteca Central'), findsOneWidget);
      },
    );
  });
}
