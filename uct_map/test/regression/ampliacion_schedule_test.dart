import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/core/network/api_endpoints.dart';
import 'package:uct_map/core/network/api_exception.dart';
import 'package:uct_map/data/datasources/schedule_remote_ds.dart';
import 'package:uct_map/domain/entities/office_hour.dart';
import 'package:uct_map/domain/entities/schedule_meeting.dart';
import 'package:uct_map/domain/entities/lost_object.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/schedule_repository.dart';

import 'session_fixture.dart' as roles;

Map<String, dynamic> meeting(
  String teacher,
  String student, [
  String status = 'Pending',
]) => {
  'id': 'meeting',
  'teacherRefId': teacher,
  'studentRefId': student,
  'structureRefId': null,
  'scheduledAt': '2030-01-01T09:00:00',
  'durationMinutes': 30,
  'status': status,
};
http.Response json(Object body) => http.Response(jsonEncode(body), 200);

void main() {
  tearDown(ApiClientProvider.reset);
  group('Reprogramación de citas', () {
    final start = DateTime.now().add(const Duration(days: 2));
    final target = start.add(const Duration(minutes: 15));
    final original = ScheduleMeeting.fromJson({
      ...meeting('teacher', 'student', 'Confirmed'),
      'scheduledAt': start.toUtc().toIso8601String(),
      'structureRefId': 'place',
    });

    final current = {
      ...original.toJson(),
      'scheduledAt': start.toUtc().toIso8601String(),
    };

    test(
      'excluye la cita actual y Teacher solo consulta su propia agenda',
      () async {
        final session = await roles.signIn('Teacher');
        addTearDown(session.dispose);
        await roles.account(session, 'teacher', 'Teacher');
        var reads = 0;
        ApiClientProvider.initialize(
          session,
          innerClient: MockClient((request) async {
            reads++;
            expect(request.url.path, ApiEndpoints.scheduleMeetings);
            expect(request.url.queryParameters['teacherId'], 'teacher');
            return json([
              current,
              {
                ...current,
                'id': 'other',
                'scheduledAt': target.toUtc().toIso8601String(),
              },
              {...current, 'id': 'cancelled', 'status': 'Cancelled'},
            ]);
          }),
        );
        final intervals = await ScheduleRemoteDataSource()
            .getRescheduleIntervals(original, start);
        expect(reads, 1);
        expect(intervals.single.start.isAtSameMomentAs(target), isTrue);
      },
    );

    test('valida participantes y vigencia y escribe solo horario, duración y lugar', () async {
      final session = await roles.signIn('Student');
      addTearDown(session.dispose);
      var writes = 0;
      var stale = true;
      ApiClientProvider.initialize(
        session,
        innerClient: MockClient((request) async {
          expect(request.url.path, ApiEndpoints.meeting(original.id));
          if (request.method == 'GET') {
            return json({...current, if (stale) 'status': 'Cancelled'});
          }
          expect(request.method, 'PUT');
          writes++;
          expect(jsonDecode(request.body), {
            'scheduledAt': target.toUtc().toIso8601String(),
            'structureRefId': 'place',
            'durationMinutes': original.durationMinutes,
          });
          return json({
            ...current,
            'scheduledAt': target.toUtc().toIso8601String(),
          });
        }),
      );
      final source = ScheduleRemoteDataSource();
      await expectLater(
        source.rescheduleMeeting(original, target),
        throwsA(isA<ForbiddenException>()),
      );
      await roles.account(session, 'student', 'Student');
      await expectLater(
        source.rescheduleMeeting(original, target),
        throwsA(isA<StaleMeetingException>()),
      );
      expect(writes, 0);
      stale = false;
      await source.rescheduleMeeting(original, target);
      expect(writes, 1);
    });
  });
  group('Escritura de horarios docentes', () {
    const hour = OfficeHour(
      id: 'hour',
      teacherRefId: 'user',
      dayOfWeek: DateTime.sunday,
      startTime: '09:00',
      endTime: '12:00',
    );
    const draft = OfficeHourDraft(
      dayOfWeek: DateTime.sunday,
      startTime: '09:00',
      endTime: '12:00',
    );

    test('propietario y día se serializan según la operación', () async {
      final session = await roles.signIn('Teacher');
      addTearDown(session.dispose);
      final methods = <String>[];
      ApiClientProvider.initialize(
        session,
        innerClient: MockClient((request) async {
          final method = request.method;
          methods.add(method);
          expect(
            request.url.path,
            method == 'POST'
                ? ApiEndpoints.officeHours
                : ApiEndpoints.officeHour(hour.id),
          );
          expect(request.headers['authorization'], 'Bearer ${session.token}');
          if (method == 'DELETE') return http.Response('', 204);
          expect(jsonDecode(request.body), {
            if (method == 'POST') 'teacherRefId': 'user',
            'dayOfWeek': 0,
            'startTime': '09:00:00',
            'endTime': '12:00:00',
            'structureRefId': null,
          });
          return http.Response(
            jsonEncode({...hour.toJson(), 'dayOfWeek': 'Sunday'}),
            method == 'POST' ? 201 : 200,
          );
        }),
      );
      final schedule = ScheduleRemoteDataSource();
      expect(
        (await schedule.createOfficeHour(draft)).dayOfWeek,
        DateTime.sunday,
      );
      expect((await schedule.updateOfficeHour(hour, draft)).id, hour.id);
      await schedule.deleteOfficeHour(hour);
      expect(methods, ['POST', 'PUT', 'DELETE']);
    });

    test(
      'deniega otros roles y recursos y rechaza una respuesta de otra cuenta',
      () async {
        final session = await roles.signIn('Student');
        addTearDown(session.dispose);
        var requests = 0;
        ApiClientProvider.initialize(
          session,
          innerClient: MockClient((_) async {
            requests++;
            return http.Response(
              jsonEncode({...hour.toJson(), 'teacherRefId': 'other'}),
              201,
            );
          }),
        );
        final schedule = ScheduleRemoteDataSource();
        await expectLater(
          schedule.createOfficeHour(draft),
          throwsA(isA<ForbiddenException>()),
        );
        await roles.account(session, 'other', 'Teacher');
        await expectLater(
          schedule.deleteOfficeHour(hour),
          throwsA(isA<ForbiddenException>()),
        );
        expect(requests, 0);
        await roles.account(session, 'user', 'Teacher');
        await expectLater(
          schedule.createOfficeHour(draft),
          throwsFormatException,
        );
        expect(requests, 1);
      },
    );

    test('una escritura de una sesión anterior pierde vigencia aun con el mismo token', () async {
      final session = await roles.signIn('Teacher');
      addTearDown(session.dispose);
      final started = Completer<void>();
      final finish = Completer<http.Response>();
      ApiClientProvider.initialize(
        session,
        innerClient: MockClient((_) {
          started.complete();
          return finish.future;
        }),
      );
      final write = ScheduleRemoteDataSource().updateOfficeHour(hour, draft);
      final expectation = expectLater(
        write,
        throwsA(isA<UnauthorizedException>()),
      );
      await started.future;
      await session.signInReal(
        AuthLoginResult(
          userId: 'user',
          email: 'user@uct.cl',
          token: session.token!,
        ),
      );
      finish.complete(json(hour.toJson()));
      await expectation;
    });
  });
  test('agenda envía rango solicitado y rechaza agenda ajena', () async {
    final session = await roles.signIn('Student');
    addTearDown(session.dispose);
    var own = true;
    final from = DateTime(2030);
    final to = DateTime(2030, 2);
    final client = MockClient((request) async {
      expect(
        request.url.queryParameters['from'],
        from.toUtc().toIso8601String(),
      );
      expect(request.url.queryParameters['to'], to.toUtc().toIso8601String());
      return json({
        'studentRefId': own ? 'user' : 'other',
        'meetings': [meeting('teacher', 'user')],
      });
    });
    ApiClientProvider.initialize(session, innerClient: client);
    final source = ScheduleRemoteDataSource();
    expect(await source.getMyMeetings(from: from, to: to), hasLength(1));
    own = false;
    await expectLater(
      source.getMyMeetings(from: from, to: to),
      throwsA(isA<ForbiddenException>()),
    );
    await expectLater(
      source.getMyMeetings(from: to, to: from),
      throwsArgumentError,
    );
  });
  test(
    'workload requiere Teacher y valida dueño antes de publicar resumen',
    () async {
      final session = await roles.signIn('Teacher');
      addTearDown(session.dispose);
      var own = true;
      final from = DateTime(2030);
      final to = DateTime(2030, 2);
      final client = MockClient(
        (request) async => json({
          'teacherRefId': own ? 'user' : 'other',
          'from': from.toUtc().toIso8601String(),
          'to': to.toUtc().toIso8601String(),
          'weeklyOfficeHourMinutes': 900,
          'meetingCount': 1,
          'officeHours': [],
          'meetings': [meeting('user', 'student')],
        }),
      );
      ApiClientProvider.initialize(session, innerClient: client);
      final source = ScheduleRemoteDataSource();
      expect(
        (await source.getMyWorkload(
          from: from,
          to: to,
        )).weeklyOfficeHourMinutes,
        900,
      );
      own = false;
      await expectLater(
        source.getMyWorkload(from: from, to: to),
        throwsA(isA<ForbiddenException>()),
      );
    },
  );
  test('Student solo cancela su cita y PATCH usa contrato real', () async {
    final session = await roles.signIn('Student');
    addTearDown(session.dispose);
    var patches = 0;
    ApiClientProvider.initialize(
      session,
      innerClient: MockClient((request) async {
        if (request.method == 'PATCH') {
          patches++;
          expect(request.url.path, ApiEndpoints.meetingStatus('meeting'));
          expect(jsonDecode(request.body), {'status': 'cancelled'});
          return json(meeting('teacher', 'user', 'Cancelled'));
        }
        return json(meeting('teacher', 'user'));
      }),
    );
    final source = ScheduleRemoteDataSource();
    await expectLater(
      source.updateMeetingStatus('meeting', MeetingStatus.confirmed),
      throwsA(isA<ForbiddenException>()),
    );
    expect(patches, 0);
    expect(
      await source.updateMeetingStatus('meeting', MeetingStatus.cancelled),
      isTrue,
    );
    expect(patches, 1);
  });
  test('respuestas tardías no publican cambio tras logout', () async {
    final session = await roles.signIn('Teacher');
    addTearDown(session.dispose);
    ApiClientProvider.initialize(
      session,
      innerClient: MockClient((request) async {
        if (request.method == 'PATCH') {
          await session.signOut();
          return json(meeting('user', 'student', 'Confirmed'));
        }
        return json(meeting('user', 'student'));
      }),
    );
    await expectLater(
      ScheduleRemoteDataSource().updateMeetingStatus(
        'meeting',
        MeetingStatus.confirmed,
      ),
      throwsA(isA<UnauthorizedException>()),
    );
  });
  test('mapea identificador de Incident actualizado sin fabricar uno', () {
    expect(
      LostObject.fromJson({'lostObjectId': 'real-id', 'status': 'Pending'}).id,
      'real-id',
    );
    expect(LostObject.fromJson({'status': 'Pending'}).id, isEmpty);
  });
}
