import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/dashboard/management_dashboard.dart';
import 'package:uct_map/application/dashboard/student_dashboard.dart';
import 'package:uct_map/application/navigation/campus_location.dart';
import 'package:uct_map/data/models/campus_location_dto.dart';
import 'package:uct_map/data/models/lost_object_dto.dart';
import 'package:uct_map/data/models/report_dto.dart';
import 'package:uct_map/domain/entities/building.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/entities/campus_map_target.dart';
import 'package:uct_map/domain/entities/lost_object.dart';
import 'package:uct_map/domain/entities/managed_user.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/room.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/structure.dart';
import 'package:uct_map/domain/entities/ticket.dart';
import 'package:uct_map/domain/repositories/campus_repository.dart';
import 'package:uct_map/domain/repositories/identity_repository.dart';
import 'package:uct_map/domain/repositories/lost_objects_repository.dart';
import 'package:uct_map/domain/repositories/reports_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';

class _FakeScheduleRepo implements ScheduleRepository {
  List<ScheduleMeeting> meetings = [];
  List<OfficeHour> officeHours = [];
  bool throwOnOfficeHours = false;

  @override
  Future<List<ScheduleMeeting>> getMyMeetings({
    DateTime? from,
    DateTime? to,
  }) async => meetings;

  @override
  Future<List<OfficeHour>> getOfficeHours(String teacherId) async {
    if (throwOnOfficeHours) throw Exception('err');
    return officeHours;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeIdentityRepo implements IdentityRepository {
  List<ManagedUser> users = [];
  bool throwOnUsers = false;

  @override
  Future<List<ManagedUser>> getUsers() async {
    if (throwOnUsers) throw Exception('err');
    return users;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusRepo implements CampusRepository {
  Campus campus = const Campus(
    id: 'c1',
    name: 'San Francisco',
    address: 'Av. Alemania',
    latitude: -38.7,
    longitude: -72.6,
  );
  Structure structure = const Structure(
    id: 'str-1',
    campusId: 'c1',
    categoryId: 'cat-1',
    name: 'Oficina 101',
    latitude: -38.7,
    longitude: -72.6,
  );
  Building building = const Building(
    id: 'b-1',
    campusId: 'c1',
    name: 'Edificio A',
    floorsCount: 3,
    latitude: -38.7,
    longitude: -72.6,
  );
  Room room = const Room(
    id: 'r-1',
    buildingId: 'b-1',
    categoryId: 'cat-1',
    name: 'Sala 101',
    floor: 1,
  );
  List<StructureLocationDto> structureLocations = const [
    StructureLocationDto(
      id: 'str-1',
      name: 'Oficina 101',
      location: CampusCoordinateDto(latitude: -38.7, longitude: -72.6),
      campusId: 'c1',
      categoryId: 'cat-1',
      categoryName: 'Oficina',
    ),
  ];
  List<BuildingLocationDto> buildingLocations = const [
    BuildingLocationDto(
      id: 'b-1',
      name: 'Edificio A',
      location: CampusCoordinateDto(latitude: -38.7, longitude: -72.6),
      campusId: 'c1',
      floorsCount: 3,
      schedule: '08:00-20:00',
      services: ['Biblioteca'],
    ),
  ];
  bool throwOnStructure = false;

  @override
  Future<Structure> getStructureById(String id) async {
    if (throwOnStructure) throw Exception('not found');
    return structure;
  }

  @override
  Future<List<StructureLocationDto>> getStructureLocations({
    String? campusId,
  }) async => structureLocations;

  @override
  Future<Building> getBuildingById(String id) async => building;

  @override
  Future<List<BuildingLocationDto>> getBuildingLocations({
    String? campusId,
  }) async => buildingLocations;

  @override
  Future<Campus> getCampusById(String id) async => campus;

  @override
  Future<Room> getRoomById(String id) async => room;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLostObjectsRepo implements LostObjectsRepository {
  PaginatedLostObjectsResponse result = const PaginatedLostObjectsResponse(
    items: [],
    totalCount: 0,
    page: 1,
    pageSize: 3,
    totalPages: 1,
  );

  @override
  Future<PaginatedLostObjectsResponse> getLostObjects({
    LostObjectFilterParams? filter,
  }) async => result;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReportsRepo implements ReportsRepository {
  PaginatedReportsResponse result = const PaginatedReportsResponse(
    items: [],
    totalCount: 0,
    page: 1,
    pageSize: 3,
    totalPages: 1,
  );

  @override
  Future<PaginatedReportsResponse> getReports({
    ReportFilterParams? filter,
  }) async => result;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('student_dashboard', () {
    test('loadNextStudentMeeting y loadNextTeacherMeeting retornan la cita más próxima y validan dueño', () async {
      final schedule = _FakeScheduleRepo();
      final future1 = DateTime.now().add(const Duration(hours: 3));
      final future2 = DateTime.now().add(const Duration(hours: 1));
      schedule.meetings = [
        ScheduleMeeting(
          id: 'm1',
          teacherRefId: 't1',
          studentRefId: 's1',
          structureRefId: 'str-1',
          scheduledAt: future1,
          status: MeetingStatus.confirmed,
        ),
        ScheduleMeeting(
          id: 'm2',
          teacherRefId: 't1',
          studentRefId: 's1',
          structureRefId: 'str-1',
          scheduledAt: future2,
          status: MeetingStatus.pending,
        ),
      ];

      final nextStudent = await loadNextStudentMeeting(schedule, 's1');
      expect(nextStudent?.id, 'm2');

      final nextTeacher = await loadNextTeacherMeeting(schedule, 't1');
      expect(nextTeacher?.id, 'm2');

      expect(
        () => loadNextStudentMeeting(schedule, 'otro-s'),
        throwsFormatException,
      );
    });

    test(
      'loadDashboardDay carga citas, horas de atención, nombres y ubicaciones',
      () async {
        final schedule = _FakeScheduleRepo();
        final identity = _FakeIdentityRepo();
        final campus = _FakeCampusRepo();
        final now = DateTime(2026, 11, 16, 8, 0); // Monday

        schedule.meetings = [
          ScheduleMeeting(
            id: 'm1',
            teacherRefId: 't1',
            studentRefId: 's1',
            structureRefId: 'str-1',
            scheduledAt: DateTime(2026, 11, 16, 10, 0),
            status: MeetingStatus.confirmed,
          ),
          ScheduleMeeting(
            id: 'm2',
            teacherRefId: 't1',
            studentRefId: 's2',
            structureRefId: 'str-1',
            scheduledAt: DateTime(2026, 11, 16, 12, 0),
            status: MeetingStatus.pending,
          ),
        ];
        schedule.officeHours = [
          const OfficeHour(
            id: 'oh2',
            teacherRefId: 't1',
            structureRefId: 'str-1',
            dayOfWeek: 1,
            startTime: '14:00',
            endTime: '15:00',
          ),
          const OfficeHour(
            id: 'oh1',
            teacherRefId: 't1',
            structureRefId: 'str-1',
            dayOfWeek: 1,
            startTime: '09:00',
            endTime: '10:00',
          ),
        ];
        identity.users = const [
          ManagedUser(
            id: 's1',
            name: 'Ana',
            email: 'a@uct.cl',
            role: 'Estudiante',
            isSuspended: false,
          ),
          ManagedUser(
            id: 's2',
            name: 'Luis',
            email: 'l@uct.cl',
            role: 'Estudiante',
            isSuspended: false,
          ),
        ];

        final day = await loadDashboardDay(
          schedule: schedule,
          identity: identity,
          campus: campus,
          userId: 't1',
          teacher: true,
          checkSession: () {},
          now: now,
        );

        expect(day.next?.id, 'm1');
        expect(day.otherToday.map((m) => m.id), ['m2']);
        expect(day.hours.map((h) => h.id), ['oh1', 'oh2']);
        expect(day.names, {'s1': 'Ana', 's2': 'Luis'});
        expect(day.locations['str-1'], 'Oficina 101');
        expect(day.hoursUnavailable, isFalse);
        expect(day.labelsIncomplete, isFalse);
      },
    );

    test('loadDashboardDay marca hoursUnavailable y labelsIncomplete cuando hay fallos parciales', () async {
      final schedule = _FakeScheduleRepo()..throwOnOfficeHours = true;
      final identity = _FakeIdentityRepo()..throwOnUsers = true;
      final campus = _FakeCampusRepo()..throwOnStructure = true;
      final now = DateTime(2026, 11, 16, 8, 0);

      schedule.meetings = [
        ScheduleMeeting(
          id: 'm1',
          teacherRefId: 't1',
          studentRefId: 's1',
          structureRefId: 'str-1',
          scheduledAt: DateTime(2026, 11, 16, 10, 0),
          status: MeetingStatus.confirmed,
        ),
      ];

      final day = await loadDashboardDay(
        schedule: schedule,
        identity: identity,
        campus: campus,
        userId: 't1',
        teacher: true,
        checkSession: () {},
        now: now,
      );

      expect(day.hoursUnavailable, isTrue);
      expect(day.labelsIncomplete, isTrue);
    });
  });

  group('management_dashboard', () {
    test(
      'loadAdminDashboard calcula resumen y rechaza IDs inválidos o duplicados',
      () async {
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

        final summary = await loadAdminDashboard(repo, () {});
        expect(summary.total, 2);
        expect(summary.suspended, 1);
        expect(summary.active, 1);

        repo.users = const [
          ManagedUser(
            id: '1',
            name: 'A',
            email: 'a@uct.cl',
            role: 'Estudiante',
            isSuspended: false,
          ),
          ManagedUser(
            id: '1',
            name: 'B',
            email: 'b@uct.cl',
            role: 'Estudiante',
            isSuspended: false,
          ),
        ];
        expect(() => loadAdminDashboard(repo, () {}), throwsFormatException);
      },
    );

    test('loadObjectsDashboard retorna resumen y valida inconsistencia de totalCount', () async {
      final repo = _FakeLostObjectsRepo();
      const obj = LostObject(
        id: 'o1',
        title: 'Llaves',
        description: 'Llaves con llavero azul',
        status: LostObjectStatus.pending,
        photoUrl: 'https://example.com/photo.jpg',
        structureId: 'str-1',
      );
      repo.result = const PaginatedLostObjectsResponse(
        items: [obj],
        totalCount: 1,
        page: 1,
        pageSize: 3,
        totalPages: 1,
      );

      final summary = await loadObjectsDashboard(repo, () {});
      expect(summary.total, 1);
      expect(summary.recent.length, 1);
      expect(summary.missingIds, isFalse);

      repo.result = const PaginatedLostObjectsResponse(
        items: [],
        totalCount: 5,
        page: 1,
        pageSize: 3,
        totalPages: 2,
      );
      expect(() => loadObjectsDashboard(repo, () {}), throwsFormatException);
    });

    test('loadComplaintsDashboard retorna resumen y valida inconsistencia de totalCount', () async {
      final repo = _FakeReportsRepo();
      final ticket = Ticket(
        id: 't1',
        structureRefId: 'str-1',
        ticketType: TicketStatus.pending,
        isActive: true,
        reportedAt: DateTime(2026, 11, 10),
        complaintDetails: const ComplaintDetails(
          title: 'Luz quemada',
          description: 'Sin luz en pasillo',
          status: ComplaintStatus.claim,
        ),
      );
      repo.result = PaginatedReportsResponse(
        items: [ticket],
        totalCount: 1,
        page: 1,
        pageSize: 3,
        totalPages: 1,
      );

      final summary = await loadComplaintsDashboard(repo, () {});
      expect(summary.total, 1);
      expect(summary.recent.length, 1);

      repo.result = const PaginatedReportsResponse(
        items: [],
        totalCount: 3,
        page: 1,
        pageSize: 3,
        totalPages: 1,
      );
      expect(() => loadComplaintsDashboard(repo, () {}), throwsFormatException);
    });
  });

  group('campus_location', () {
    test(
      'resolveCampusLocation resuelve estructura, edificio y sala',
      () async {
        final repo = _FakeCampusRepo();

        final strLoc = await resolveCampusLocation(
          repo,
          const CampusMapTarget.structure('str-1'),
        );
        expect(strLoc.name, 'Oficina 101');
        expect(strLoc.campus.id, 'c1');

        final bldLoc = await resolveCampusLocation(
          repo,
          const CampusMapTarget.building('b-1'),
        );
        expect(bldLoc.name, 'Edificio A');
        expect(bldLoc.building?.services, ['Biblioteca']);

        final roomLoc = await resolveCampusLocation(
          repo,
          const CampusMapTarget.building('b-1', roomId: 'r-1'),
        );
        expect(roomLoc.name, 'Sala 101');
        expect(roomLoc.room?.id, 'r-1');
      },
    );

    test('resolveCampusLocation lanza LocationUnavailable ante IDs vacíos, desajustes o coordenadas inválidas', () async {
      final repo = _FakeCampusRepo();

      expect(
        () => resolveCampusLocation(repo, const CampusMapTarget.structure(' ')),
        throwsA(isA<LocationUnavailable>()),
      );
      expect(
        () => resolveCampusLocation(repo, const CampusMapTarget.building('')),
        throwsA(isA<LocationUnavailable>()),
      );

      repo.structureLocations = const [
        StructureLocationDto(
          id: 'str-1',
          name: 'Bad',
          location: CampusCoordinateDto(latitude: 120, longitude: -72.6),
          campusId: 'c1',
          categoryId: 'cat-1',
          categoryName: 'Oficina',
        ),
      ];
      expect(
        () => resolveCampusLocation(
          repo,
          const CampusMapTarget.structure('str-1'),
        ),
        throwsA(isA<LocationUnavailable>()),
      );

      repo.room = const Room(
        id: 'r-1',
        buildingId: 'other-b',
        categoryId: 'cat-1',
        name: 'Sala',
        floor: 1,
      );
      expect(
        () => resolveCampusLocation(
          repo,
          const CampusMapTarget.building('b-1', roomId: 'r-1'),
        ),
        throwsA(isA<LocationUnavailable>()),
      );
    });
  });
}
