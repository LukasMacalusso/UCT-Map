import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/data/models/campus_location_dto.dart';
import 'package:uct_map/data/models/category_model.dart';
import 'package:uct_map/data/models/room_model.dart';
import 'package:uct_map/data/models/structure_model.dart';
import 'package:uct_map/domain/entities/booking_interval.dart';
import 'package:uct_map/domain/entities/campus_map_target.dart';
import 'package:uct_map/domain/entities/category.dart';
import 'package:uct_map/domain/entities/dashboard_academic_content.dart';
import 'package:uct_map/domain/entities/managed_user.dart';
import 'package:uct_map/domain/entities/structure.dart';
import 'package:uct_map/domain/entities/teacher_workload.dart';
import 'package:uct_map/domain/entities/user.dart';
import 'package:uct_map/domain/entities/user_role.dart';

void main() {
  group('Domain Entities', () {
    test(
      'Structure fromJson y toJson manejan camelCase, PascalCase y español',
      () {
        final s1 = Structure.fromJson({
          'id': 's1',
          'campusId': 'c1',
          'categoryId': 'cat1',
          'name': 'Tótem',
          'coordinates': {'latitude': -38.7, 'longitude': -72.6},
        });
        expect(s1.id, 's1');
        expect(s1.latitude, -38.7);
        expect(s1.toJson(), {
          'id': 's1',
          'campusId': 'c1',
          'categoryId': 'cat1',
          'name': 'Tótem',
          'coordinates': {'latitude': -38.7, 'longitude': -72.6},
        });

        final s2 = Structure.fromJson({
          'Id': 's2',
          'CampusId': 'c2',
          'CategoryId': 'cat2',
          'Name': 'Cafetería',
          'coordenadas': {'latitud': -38.8, 'longitud': -72.5},
        });
        expect(s2.name, 'Cafetería');
        expect(s2.latitude, -38.8);
        expect(s2.longitude, -72.5);
      },
    );

    test('Category fromJson y toJson', () {
      final cat = Category.fromJson({
        'Id': 'cat-1',
        'Name': 'Baños',
        'Icon': 'wc',
        'Description': 'Servicios higiénicos',
      });
      expect(cat.id, 'cat-1');
      expect(cat.name, 'Baños');
      expect(cat.toJson(), {
        'id': 'cat-1',
        'name': 'Baños',
        'icon': 'wc',
        'description': 'Servicios higiénicos',
        'order': 0,
      });
    });

    test(
      'TeacherWorkload fromJson valida rango, minutos y conteo de reuniones',
      () {
        final w = TeacherWorkload.fromJson({
          'teacherRefId': 'prof-1',
          'from': '2026-11-10T08:00:00Z',
          'to': '2026-11-17T08:00:00Z',
          'weeklyOfficeHourMinutes': 120,
          'meetingCount': 1,
          'officeHours': [
            {
              'id': 'oh-1',
              'teacherRefId': 'prof-1',
              'dayOfWeek': 'Monday',
              'startTime': '09:00',
              'endTime': '11:00',
            },
          ],
          'meetings': [
            {
              'id': 'm-1',
              'teacherRefId': 'prof-1',
              'studentRefId': 'st-1',
              'structureRefId': 'str-1',
              'scheduledAt': '2026-11-11T10:00:00Z',
              'durationMinutes': 30,
              'status': 'Confirmed',
            },
          ],
        });
        expect(w.teacherRefId, 'prof-1');
        expect(w.weeklyOfficeHourMinutes, 120);
        expect(w.officeHours.length, 1);
        expect(w.meetings.length, 1);

        expect(
          () => TeacherWorkload.fromJson({
            'teacherRefId': 'prof-1',
            'from': '2026-11-17T08:00:00Z',
            'to': '2026-11-10T08:00:00Z',
            'weeklyOfficeHourMinutes': 60,
            'meetingCount': 0,
            'officeHours': [],
            'meetings': [],
          }),
          throwsFormatException,
        );
      },
    );

    test('DashboardAcademicContent, DashboardClass y DashboardNotice validan invariantes', () {
      final start = DateTime(2026, 11, 14, 9, 0);
      final end = DateTime(2026, 11, 14, 10, 30);
      final cls = DashboardClass(
        title: 'Ingeniería de Software',
        location: 'Sala B-201',
        startsAt: start,
        endsAt: end,
      );
      final notice = DashboardNotice(title: 'Aviso', message: 'Cambio de sala');
      final content = DashboardAcademicContent(
        userId: 'u-1',
        classes: [cls],
        notices: [notice],
      );
      expect(content.classes!.single.title, 'Ingeniería de Software');
      expect(content.notices!.single.message, 'Cambio de sala');

      expect(
        () => DashboardClass(
          title: ' ',
          location: 'Sala',
          startsAt: start,
          endsAt: end,
        ),
        throwsArgumentError,
      );
      expect(
        () => DashboardClass(
          title: 'Clase',
          location: 'Sala',
          startsAt: end,
          endsAt: start,
        ),
        throwsArgumentError,
      );
      expect(
        () => DashboardNotice(title: '', message: 'msg'),
        throwsArgumentError,
      );
    });

    test('ManagedUser fromJson', () {
      final user = ManagedUser.fromJson({
        'userId': 'u-9',
        'name': 'Ana',
        'email': 'ana@uct.cl',
        'role': 'Estudiante',
        'isSuspended': true,
      });
      expect(user.id, 'u-9');
      expect(user.isSuspended, isTrue);
    });

    test('BookingInterval overlaps detecta solapamientos y bordes', () {
      final interval = BookingInterval(
        start: DateTime(2026, 11, 14, 10, 0),
        end: DateTime(2026, 11, 14, 10, 30),
      );
      expect(interval.overlaps(DateTime(2026, 11, 14, 10, 0)), isTrue);
      expect(interval.overlaps(DateTime(2026, 11, 14, 9, 45)), isTrue);
      expect(interval.overlaps(DateTime(2026, 11, 14, 10, 30)), isFalse);
      expect(interval.overlaps(DateTime(2026, 11, 14, 9, 30)), isFalse);
    });

    test('CampusMapTarget building y structure', () {
      const b = CampusMapTarget.building('b-1', roomId: 'r-2');
      expect(b.buildingId, 'b-1');
      expect(b.roomId, 'r-2');
      expect(b.structureId, isNull);

      const s = CampusMapTarget.structure('s-1');
      expect(s.structureId, 's-1');
      expect(s.buildingId, isNull);
      expect(s.roomId, isNull);
    });

    test('User fromJson, igualdad, hashCode, role y hasRole', () {
      final u1 = User.fromJson({
        'userId': 'u-1',
        'email': 'u1@uct.cl',
        'name': '  ',
        'roles': ['docente', 'admin'],
        'registrationDate': '2026-01-01T00:00:00Z',
      });
      final u2 = User(
        id: 'u-1',
        email: 'u1@uct.cl',
        name: null,
        roles: const [UserRole.profesor, UserRole.administrador],
        registrationDate: DateTime.parse('2026-01-01T00:00:00Z'),
      );
      expect(u1, equals(u2));
      expect(u1.hashCode, equals(u2.hashCode));
      expect(u1.role, UserRole.profesor);
      expect(u1.hasRole(UserRole.administrador), isTrue);

      final emptyRoles = User(
        id: 'u-2',
        email: 'u2@uct.cl',
        roles: const [],
        registrationDate: DateTime(2026),
      );
      expect(emptyRoles.role, UserRole.desconocido);
    });

    test('UserRole.fromString y toShortString cubren todos los roles', () {
      expect(UserRole.fromString({'nombre': 'invitado'}), UserRole.invitado);
      expect(
        UserRole.fromString('funcionario_objetos'),
        UserRole.funcionarioObjetos,
      );
      expect(
        UserRole.fromString('ComplaintsOfficer'),
        UserRole.funcionarioQuejas,
      );
      expect(UserRole.fromString('otro'), UserRole.desconocido);

      for (final r in UserRole.values) {
        expect(r.toShortString(), isNotEmpty);
      }
    });
  });

  group('Data Models & DTOs', () {
    test('BuildingLocationDto parsea services como String, List y null, y rechaza otros tipos', () {
      final fromStr = BuildingLocationDto.fromJson({
        'id': 'b1',
        'name': 'Edificio A',
        'location': {'latitude': -38.7, 'longitude': -72.6},
        'metadata': {
          'campusId': 'c1',
          'floorsCount': 3,
          'schedule': '08:00-20:00',
          'services': 'Biblioteca, Casino, ',
        },
      });
      expect(fromStr.services, ['Biblioteca', 'Casino']);
      expect(fromStr.floorsCount, 3);

      final fromList = BuildingLocationDto.fromJson({
        'id': 'b2',
        'name': 'Edificio B',
        'location': {'latitude': -38.7, 'longitude': -72.6},
        'metadata': {
          'campusId': 'c1',
          'floorsCount': 2,
          'services': ['Lab', 'Sala Estudio'],
        },
      });
      expect(fromList.services, ['Lab', 'Sala Estudio']);

      final fromNull = BuildingLocationDto.fromJson({
        'id': 'b3',
        'name': 'Edificio C',
        'location': {'latitude': -38.7, 'longitude': -72.6},
        'metadata': {'campusId': 'c1', 'floorsCount': 1, 'services': null},
      });
      expect(fromNull.services, isEmpty);

      expect(
        () => BuildingLocationDto.fromJson({
          'id': 'b4',
          'name': 'Edificio D',
          'location': {'latitude': -38.7, 'longitude': -72.6},
          'metadata': {'campusId': 'c1', 'floorsCount': 1, 'services': 123},
        }),
        throwsFormatException,
      );
    });

    test('StructureLocationDto fromJson', () {
      final dto = StructureLocationDto.fromJson({
        'id': 's1',
        'name': 'Kiosco',
        'location': {'latitude': -38.73, 'longitude': -72.60},
        'metadata': {
          'campusId': 'c1',
          'categoryId': 'cat1',
          'categoryName': 'Servicios',
        },
      });
      expect(dto.id, 's1');
      expect(dto.categoryName, 'Servicios');
      expect(dto.location.latitude, -38.73);
    });

    test('CategoryModel, RoomModel y StructureModel fromJson', () {
      final cat = CategoryModel.fromJson({
        'id': '1',
        'name': 'Salas',
        'icon': 'room',
        'description': 'Salas de clases',
      });
      expect(cat.toJson()['name'], 'Salas');

      final room = RoomModel.fromJson({
        'id': 'r1',
        'buildingId': 'b1',
        'categoryId': 'cat1',
        'name': 'Sala 101',
        'floor': 1,
        'number': '101',
      });
      expect(room.floor, 1);
      expect(room.number, '101');

      final structure = StructureModel.fromJson({
        'id': 'st1',
        'campusId': 'c1',
        'categoryId': 'cat1',
        'name': 'Entrada',
        'latitude': -38.7,
        'longitude': -72.6,
      });
      expect(structure.latitude, -38.7);
      expect(structure.longitude, -72.6);
    });
  });
}
