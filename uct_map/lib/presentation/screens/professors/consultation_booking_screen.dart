import 'package:flutter/material.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/app_permission.dart';
import '../../../domain/entities/booking_interval.dart';
import '../../../domain/entities/office_hour.dart';
import '../../../domain/entities/professor.dart';
import '../../../domain/entities/schedule_meeting.dart';
import '../../../domain/entities/user_role.dart';
import '../../../domain/repositories/schedule_repository.dart';
import '../login/session_required_view.dart';

class ConsultationBookingScreen extends StatefulWidget {
  const ConsultationBookingScreen({
    super.key,
    required Professor this.professor,
    required this.repository,
    required this.locations,
  }) : meeting = null,
       contactName = null,
       locationName = null;

  const ConsultationBookingScreen.reschedule({
    super.key,
    required ScheduleMeeting this.meeting,
    required MeetingRescheduleRepository this.repository,
    this.contactName,
    this.locationName,
  }) : professor = null,
       locations = const {};

  final Professor? professor;
  final ScheduleRepository repository;
  final Map<String, String> locations;
  final ScheduleMeeting? meeting;
  final String? contactName;
  final String? locationName;

  @override
  State<ConsultationBookingScreen> createState() =>
      _ConsultationBookingScreenState();
}

class _ConsultationBookingScreenState extends State<ConsultationBookingScreen> {
  final _session = ApiClientProvider.session;
  late final String? _token = _session.token;
  late final int _revision = _session.revision;
  late final bool _teacher = _session.currentUser?.role == UserRole.profesor;
  bool get _sameSession =>
      _session.isAuthenticated &&
      _session.token == _token &&
      _session.revision == _revision;
  bool get _canOpen {
    final user = _session.currentUser;
    final meeting = widget.meeting;
    if (!_sameSession || user == null) return false;
    if (meeting == null) {
      return AppPermission.bookConsultation.allows(user.role);
    }
    return _teacher
        ? user.role == UserRole.profesor && user.id == meeting.teacherRefId
        : user.role == UserRole.estudiante && user.id == meeting.studentRefId;
  }

  late final DateTime _firstDate = DateUtils.dateOnly(DateTime.now());
  late final DateTime _defaultLastDate = DateTime(
    _firstDate.year,
    _firstDate.month,
    _firstDate.day + 60,
  );
  DateTime get _lastDate {
    final meeting = widget.meeting;
    final existing = meeting == null
        ? null
        : DateUtils.dateOnly(meeting.scheduledAt.toLocal());
    return existing != null && existing.isAfter(_defaultLastDate)
        ? existing
        : _defaultLastDate;
  }

  DateTime? _date;
  DateTime? _start;
  bool _sending = false;
  ({DateTime start, int duration, String? location})? _uncertainBooking;
  late int _durationMinutes = widget.meeting?.durationMinutes ?? 30;
  late List<OfficeHour> _hours = widget.professor?.officeHours ?? const [];
  bool _loadingHours = false;
  bool _hoursFailed = false;
  bool _stale = false;
  String? _error;
  String? _availabilityError;
  bool _loadingAvailability = true;
  int _availabilityRequest = 0;
  List<BookingInterval> _busy = [];
  final List<BookingInterval> _rejected = [];

  List<DateTime> _attentionSlots(DateTime date) {
    final now = DateTime.now();
    final slots =
        _hours
            .expand(
              (hour) => hour.slotsOn(date, durationMinutes: _durationMinutes),
            )
            .where(
              (start) =>
                  start.isAfter(now) &&
                  !(widget.meeting?.scheduledAt.isAtSameMomentAs(start) ??
                      false),
            )
            .toSet()
            .toList()
          ..sort();
    return slots;
  }

  List<DateTime> _slots(DateTime date) {
    if (_loadingAvailability || _availabilityError != null || _date != date) {
      return [];
    }
    return _attentionSlots(date)
        .where(
          (start) => ![..._busy, ..._rejected].any(
            (interval) =>
                interval.overlaps(start, durationMinutes: _durationMinutes),
          ),
        )
        .toList();
  }

  Future<void> _refreshAvailability(DateTime date, {String? notice}) async {
    if (!_canOpen) return;
    final request = ++_availabilityRequest;
    final previous = _start;
    setState(() {
      _date = date;
      _start = null;
      _busy = [];
      _loadingAvailability = true;
      _availabilityError = null;
      _error = notice;
    });
    try {
      final meeting = widget.meeting;
      final busy = meeting == null
          ? await widget.repository.getBusyIntervals(
              teacherId: widget.professor!.id,
              date: date,
            )
          : await (widget.repository as MeetingRescheduleRepository)
                .getRescheduleIntervals(meeting, date);
      if (!mounted || request != _availabilityRequest || !_sameSession) {
        return;
      }
      setState(() {
        _busy = busy;
        _loadingAvailability = false;
        final slots = _slots(date);
        _start = slots.contains(previous)
            ? previous
            : meeting == null
            ? slots.firstOrNull
            : null;
      });
    } catch (error) {
      if (!mounted || request != _availabilityRequest || !_sameSession) {
        return;
      }
      setState(() {
        _loadingAvailability = false;
        _stale = error is StaleMeetingException;
        _availabilityError = widget.meeting == null
            ? 'No se pudo comprobar qué horas están libres. Reintenta antes de reservar.'
            : 'No se pudo comprobar qué horas están libres. Reintenta antes de continuar.';
      });
    }
  }

  @override
  void dispose() {
    _availabilityRequest++;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (!_canOpen) return;
    if (widget.meeting != null) {
      _loadHours();
    } else {
      _selectInitialDate();
    }
  }

  Future<void> _loadHours() async {
    if (!_canOpen || _loadingHours) return;
    final meeting = widget.meeting!;
    setState(() {
      _loadingHours = true;
      _hoursFailed = false;
    });
    try {
      final hours = await widget.repository.getOfficeHours(
        meeting.teacherRefId,
      );
      if (!mounted || !_sameSession) return;
      if (hours.any((hour) => hour.teacherRefId != meeting.teacherRefId)) {
        throw const ForbiddenException();
      }
      setState(() {
        _hours = hours;
        _loadingHours = false;
      });
      _selectInitialDate();
    } catch (_) {
      if (!mounted || !_sameSession) return;
      setState(() {
        _loadingHours = false;
        _hoursFailed = true;
      });
    }
  }

  void _selectInitialDate() {
    final meeting = widget.meeting;
    if (meeting != null) {
      final existing = DateUtils.dateOnly(meeting.scheduledAt.toLocal());
      if (!existing.isBefore(_firstDate) &&
          _attentionSlots(existing).isNotEmpty) {
        _refreshAvailability(existing);
        return;
      }
    }
    for (var offset = 0; offset <= 60; offset++) {
      final date = DateTime(
        _firstDate.year,
        _firstDate.month,
        _firstDate.day + offset,
      );
      final slots = _attentionSlots(date);
      if (slots.isNotEmpty) {
        _date = date;
        break;
      }
    }
    if (_date != null) {
      _refreshAvailability(_date!);
    } else {
      _loadingAvailability = false;
    }
  }

  Future<void> _changeDuration(int minutes) async {
    if (_sending || minutes == _durationMinutes) return;
    _availabilityRequest++;
    setState(() {
      _durationMinutes = minutes;
      _start = null;
      _busy = [];
    });
    DateTime? date = _date;
    if (date == null || _attentionSlots(date).isEmpty) {
      date = null;
      for (var offset = 0; offset <= 60; offset++) {
        final day = DateTime(
          _firstDate.year,
          _firstDate.month,
          _firstDate.day + offset,
        );
        if (_attentionSlots(day).isNotEmpty) {
          date = day;
          break;
        }
      }
    }
    if (date == null) {
      setState(() {
        _date = null;
        _loadingAvailability = false;
        _availabilityError = null;
      });
      return;
    }
    await _refreshAvailability(date);
  }

  String _dateLabel(DateTime date) {
    const days = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    return '${days[date.weekday - 1]}, ${date.day}/${date.month}/${date.year}';
  }

  String _message(Object error) {
    if (error is NetworkException) {
      return 'No se pudo conectar. Conservamos tu selección; revisa tu conexión y reintenta.';
    }
    if (error is ApiException) {
      return switch (error.statusCode) {
        409 => 'Ese horario tiene un conflicto con otra cita del docente, estudiante o lugar. Elige otra hora.',
        400 => 'El servidor rechazó los datos de la cita. Revisa la fecha, la hora y el lugar antes de reintentar.',
        401 =>
          'Tu sesión venció. Inicia sesión nuevamente para solicitar la cita.',
        403 => 'Tu cuenta no tiene permiso para solicitar esta cita.',
        _ => 'El servicio de citas no está disponible. Conservamos tu selección para que reintentes.',
      };
    }
    return 'No se pudo confirmar la solicitud. Comprueba si la cita ya se registró antes de reintentar para evitar duplicados.';
  }

  Future<void> _checkBooking() async {
    final booking = _uncertainBooking;
    if (booking == null || !_canOpen || _sending) return;
    final original = widget.meeting;
    setState(() => _sending = true);
    final day = DateUtils.dateOnly(booking.start);
    try {
      final meetings = await widget.repository.getMyMeetings(
        from: day,
        to: DateTime(day.year, day.month, day.day + 1),
      );
      if (!mounted || !_sameSession) return;
      final found = meetings.any(
        (meeting) =>
            meeting.status != MeetingStatus.cancelled &&
            meeting.teacherRefId ==
                (original?.teacherRefId ?? widget.professor!.id) &&
            (original == null ||
                (meeting.id == original.id &&
                    meeting.studentRefId == original.studentRefId)) &&
            meeting.structureRefId == booking.location &&
            meeting.durationMinutes == booking.duration &&
            meeting.scheduledAt.isAtSameMomentAs(booking.start),
      );
      if (found) {
        Navigator.pop(context, true);
        return;
      }
      setState(() => _uncertainBooking = null);
      await _refreshAvailability(
        day,
        notice: original == null
            ? 'La cita aún no aparece en tu agenda. Verifica la hora disponible antes de volver a solicitarla.'
            : 'El cambio aún no aparece en tu agenda. Verifica la disponibilidad antes de volver a guardar.',
      );
    } catch (_) {
      if (!mounted || !_sameSession) return;
      setState(() {
        _error = original == null
            ? 'No se pudo comprobar si se registró la cita. Consulta el estado antes de volver a enviarla.'
            : 'No se pudo comprobar si cambió la cita. Consulta el estado antes de volver a guardar.';
      });
    } finally {
      if (mounted && _sameSession) {
        setState(() => _sending = false);
      }
    }
  }

  Future<void> _submit() async {
    if (_sending ||
        _uncertainBooking != null ||
        _stale ||
        _loadingAvailability ||
        _availabilityError != null ||
        !_canOpen) {
      return;
    }
    final start = _start;
    final meeting = widget.meeting;
    final hours = _hours
        .where(
          (h) =>
              start != null &&
              h.contains(start, durationMinutes: _durationMinutes),
        )
        .toList();
    if (start == null || !start.isAfter(DateTime.now()) || hours.isEmpty) {
      setState(
        () => _error =
            'Elige una fecha futura y una hora dentro de la atención docente.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final location = meeting == null
        ? hours.first.structureRefId
        : meeting.structureRefId;
    try {
      if (meeting == null) {
        await widget.repository.createMeeting(
          teacherRefId: widget.professor!.id,
          structureRefId: location ?? '',
          scheduledAt: start,
          durationMinutes: _durationMinutes,
        );
      } else {
        await (widget.repository as MeetingRescheduleRepository)
            .rescheduleMeeting(meeting, start);
      }
      if (!mounted || !_sameSession) return;
      setState(() => _sending = false);
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted || !_sameSession) return;
      setState(() => _sending = false);
      if (error is NetworkException ||
          (meeting != null &&
              (error is ServerException || error is FormatException))) {
        _uncertainBooking = (
          start: start,
          duration: _durationMinutes,
          location: location,
        );
        await _checkBooking();
      } else if (meeting != null &&
          (error is StaleMeetingException ||
              error is NotFoundException ||
              error is ForbiddenException)) {
        setState(() => _stale = true);
      } else if (error is ApiException && error.statusCode == 409) {
        _rejected.add(
          BookingInterval(
            start: start,
            end: start.add(Duration(minutes: _durationMinutes)),
          ),
        );
        await _refreshAvailability(
          _date!,
          notice: 'Ese horario acaba de ocuparse. Lo retiramos de las opciones; elige otra hora.',
        );
      } else {
        setState(() => _error = _message(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) => SessionRequiredView(
    permission: widget.meeting != null && _teacher
        ? AppPermission.teacherSchedule
        : AppPermission.bookConsultation,
    builder: (context) {
      if (!_canOpen) {
        return Scaffold(
          appBar: AppBar(title: const Text('Sesión cambiada')),
          body: const Center(
            child: Text('Vuelve a abrir la reserva desde tu cuenta.'),
          ),
        );
      }
      final theme = Theme.of(context);
      final date = _date;
      final start = _start;
      final meeting = widget.meeting;
      final hours = _hours.where(
        (h) =>
            start != null &&
            h.contains(start, durationMinutes: _durationMinutes),
      );
      final locationId = meeting == null
          ? (hours.isEmpty ? null : hours.first.structureRefId)
          : meeting.structureRefId;
      final location = meeting == null
          ? widget.locations[locationId] ?? 'Ubicación no informada'
          : widget.locationName ??
                (locationId == null
                    ? 'Ubicación no informada'
                    : 'Ubicación no disponible');
      final name = widget.professor?.name ?? widget.contactName;
      final localizations = MaterialLocalizations.of(context);
      final stateContent = _stale
          ? <Widget>[
              const Text(
                'La cita cambió o ya no está disponible. Vuelve a la agenda para actualizarla.',
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Volver a la agenda'),
              ),
            ]
          : _loadingHours
          ? <Widget>[
              const LinearProgressIndicator(
                semanticsLabel: 'Cargando horario de atención',
              ),
            ]
          : _hoursFailed
          ? <Widget>[
              const Text('No se pudo cargar el horario de atención.'),
              TextButton.icon(
                onPressed: _loadHours,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ]
          : null;

      final appBar = AppBar(
        title: Text(meeting == null ? 'Agendar consulta' : 'Reprogramar cita'),
        backgroundColor: AppColors.uctBlue,
        foregroundColor: Colors.white,
      );
      if (stateContent != null) {
        return Scaffold(
          backgroundColor: const Color(0xFFF3F5F8),
          appBar: appBar,
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: stateContent,
          ),
        );
      }
      return PopScope(
        canPop: !_sending,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F5F8),
          appBar: appBar,
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.uctBlue,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.event_available_outlined,
                              color: AppColors.uctYellow,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                meeting == null
                                    ? 'Elige cuándo consultar'
                                    : 'Elige otra fecha u hora',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          meeting == null
                              ? 'Selecciona la duración de tu consulta. La reserva se confirma con el servicio al enviar la solicitud.'
                              : 'Horario actual: ${_dateLabel(meeting.scheduledAt.toLocal())}, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(meeting.scheduledAt.toLocal()), alwaysUse24HourFormat: true)}. Se conservan el lugar y la duración.',
                          style: const TextStyle(
                            color: Color(0xFFE0EBF5),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (meeting == null) ...[
                    DropdownButtonFormField<int>(
                      key: const ValueKey('booking-duration'),
                      initialValue: _durationMinutes,
                      isExpanded: true,
                      isDense: false,
                      decoration: const InputDecoration(
                        labelText: 'Duración de la consulta',
                        prefixIcon: Icon(Icons.schedule),
                      ),
                      items: [15, 30, 45, 60]
                          .map(
                            (minutes) => DropdownMenuItem(
                              value: minutes,
                              child: Text('$minutes minutos'),
                            ),
                          )
                          .toList(),
                      onChanged: _sending
                          ? null
                          : (value) {
                              if (value != null) _changeDuration(value);
                            },
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (date == null)
                    const Text(
                      'No hay bloques de atención para reservar en los próximos 60 días.',
                    )
                  else ...[
                    Text(
                      'Fecha de la consulta',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.uctBlue,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.uctBlue,
                        side: const BorderSide(color: Color(0xFFC1CEDB)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 2,
                        ),
                        textStyle: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.calendar_month),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(_dateLabel(date)),
                      ),
                      onPressed: _sending
                          ? null
                          : () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _attentionSlots(date).isEmpty
                                    ? null
                                    : date,
                                firstDate: _firstDate,
                                lastDate: _lastDate,
                                selectableDayPredicate: (day) =>
                                    _attentionSlots(day).isNotEmpty,
                              );
                              if (picked == null || !mounted) return;
                              await _refreshAvailability(picked);
                            },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Hora de inicio',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.uctBlue,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_loadingAvailability)
                      const LinearProgressIndicator()
                    else if (_availabilityError != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _availabilityError!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          TextButton.icon(
                            onPressed: () => _refreshAvailability(date),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ],
                      )
                    else if (_slots(date).isEmpty)
                      const Text(
                        'No quedan horas libres para este día. Elige otra fecha.',
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final slot in _slots(date))
                            ChoiceChip(
                              backgroundColor: Colors.white,
                              selectedColor: AppColors.uctBlue,
                              disabledColor: slot == start
                                  ? AppColors.uctBlue
                                  : Colors.white,
                              checkmarkColor: Colors.white,
                              labelStyle: TextStyle(
                                color: slot == start
                                    ? Colors.white
                                    : AppColors.uctBlue,
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              side: BorderSide(
                                color: slot == start
                                    ? AppColors.uctBlue
                                    : const Color(0xFFC1CEDB),
                              ),
                              label: Text(
                                localizations.formatTimeOfDay(
                                  TimeOfDay.fromDateTime(slot),
                                  alwaysUse24HourFormat: true,
                                ),
                              ),
                              selected: slot == start,
                              onSelected: _sending
                                  ? null
                                  : (_) => setState(() {
                                      _start = slot;
                                      _error = null;
                                    }),
                            ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    if (!_loadingAvailability &&
                        _availabilityError == null) ...[
                      TextButton.icon(
                        onPressed: _sending
                            ? null
                            : () => _refreshAvailability(date),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Actualizar horas'),
                      ),
                    ],
                  ],
                  if (start != null) ...[
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14003865),
                            offset: Offset(0, 4),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      child: DefaultTextStyle(
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: AppColors.ink,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                const Text(
                                  'Tu consulta',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: AppColors.uctBlue,
                                  ),
                                ),
                                Chip(
                                  label: Text('$_durationMinutes minutos'),
                                  labelStyle: theme.textTheme.labelMedium
                                      ?.copyWith(color: AppColors.uctBlue),
                                  backgroundColor: const Color(0xFFE7EEF5),
                                  side: BorderSide.none,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(start), alwaysUse24HourFormat: true)} – ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(start.add(Duration(minutes: _durationMinutes))), alwaysUse24HourFormat: true)}',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.uctBlue,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _dateLabel(start),
                              style: const TextStyle(color: AppColors.subtitle),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Divider(
                                height: 1,
                                color: AppColors.fieldBorder,
                              ),
                            ),
                            if (name != null && name.isNotEmpty)
                              Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.place_outlined,
                                  size: 20,
                                  color: AppColors.subtitle,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    location,
                                    style: const TextStyle(
                                      color: AppColors.subtitle,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.uctBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _sending
                        ? null
                        : _uncertainBooking != null
                        ? _checkBooking
                        : _loadingAvailability ||
                              _availabilityError != null ||
                              start == null
                        ? null
                        : _submit,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.event_available),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        _uncertainBooking != null
                            ? (_sending
                                  ? 'Consultando…'
                                  : 'Comprobar solicitud')
                            : meeting == null
                            ? (_sending
                                  ? 'Enviando solicitud…'
                                  : 'Solicitar cita')
                            : (_sending
                                  ? 'Guardando…'
                                  : 'Guardar nuevo horario'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _sending ? null : () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
