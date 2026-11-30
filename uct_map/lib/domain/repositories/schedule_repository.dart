import '../entities/office_hour.dart';
import '../entities/teacher_workload.dart';
import '../entities/booking_interval.dart';
import '../entities/professor.dart';
import '../entities/schedule_meeting.dart';

/// Contrato del repositorio para consumir el Schedule Service vía API Gateway.
abstract class ScheduleRepository {
  Future<List<Professor>> getProfessors();
  Future<List<OfficeHour>> getOfficeHours(String teacherId);
  Future<List<ScheduleMeeting>> getMyMeetings({DateTime? from, DateTime? to});
  Future<TeacherWorkload> getMyWorkload({
    required DateTime from,
    required DateTime to,
  });
  Future<List<BookingInterval>> getBusyIntervals({
    required String teacherId,
    required DateTime date,
  });
  Future<ScheduleMeeting> createMeeting({
    required String teacherRefId,
    required String structureRefId,
    required DateTime scheduledAt,
    String? studentRefId,
    int durationMinutes = 30,
  });
  Future<bool> updateMeetingStatus(String meetingId, MeetingStatus status);
}

abstract class TeacherScheduleRepository extends ScheduleRepository {
  Future<OfficeHour> createOfficeHour(OfficeHourDraft draft);
  Future<OfficeHour> updateOfficeHour(OfficeHour hour, OfficeHourDraft draft);
  Future<void> deleteOfficeHour(OfficeHour hour);
}

abstract class MeetingRescheduleRepository extends ScheduleRepository {
  Future<List<BookingInterval>> getRescheduleIntervals(
    ScheduleMeeting meeting,
    DateTime date,
  );
  Future<void> rescheduleMeeting(ScheduleMeeting meeting, DateTime start);
}

class StaleMeetingException implements Exception {
  const StaleMeetingException();
}
