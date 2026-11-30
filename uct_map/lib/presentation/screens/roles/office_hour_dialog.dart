import 'package:flutter/material.dart';

import '../../../application/campus/location_names.dart';
import '../../../core/network/api_client_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../domain/entities/office_hour.dart';
import '../../../domain/repositories/campus_repository.dart';

class OfficeHourDialog extends StatefulWidget {
  const OfficeHourDialog({
    super.key,
    required this.campus,
    required this.save,
    required this.refreshAgenda,
    this.hour,
    this.locationName,
    this.deleting = false,
  });

  final CampusRepository campus;
  final Future<void> Function(OfficeHourDraft draft) save;
  final VoidCallback refreshAgenda;
  final OfficeHour? hour;
  final String? locationName;
  final bool deleting;

  @override
  State<OfficeHourDialog> createState() => _OfficeHourDialogState();
}

class _OfficeHourDialogState extends State<OfficeHourDialog> {
  final _session = ApiClientProvider.session;
  late final int _revision;
  late final _start = TextEditingController(text: widget.hour?.startLabel);
  late final _end = TextEditingController(text: widget.hour?.endLabel);
  late int? _day = widget.hour?.dayOfWeek;
  late String? _structureId = widget.hour?.structureRefId;
  Future<Map<String, String>>? _locations;
  bool _busy = false;
  bool _stale = false;
  bool _confirmingEdit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _revision = _session.revision;
    _session.addListener(_sessionChanged);
  }

  bool get _active =>
      _session.isAuthenticated && _session.revision == _revision;

  void _sessionChanged() {
    if (_active) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  @override
  void dispose() {
    _session.removeListener(_sessionChanged);
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  void _loadLocations() => setState(() {
    _locations = loadLocationNames(widget.campus, includeBuildings: false);
  });

  Future<void> _submit() async {
    if (_busy || _stale || !_active) return;
    final draft = OfficeHourDraft(
      dayOfWeek: _day ?? 0,
      startTime: _start.text.trim(),
      endTime: _end.text.trim(),
      structureRefId: _structureId,
    );
    if (draft.validationError case final message? when !widget.deleting) {
      setState(() => _error = message);
      return;
    }
    if (!widget.deleting && widget.hour != null && !_confirmingEdit) {
      setState(() {
        _confirmingEdit = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(draft);
      if (mounted && _active) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted || !_active) return;
      if (error is ConflictException ||
          error is NotFoundException ||
          error is NetworkException) {
        widget.refreshAgenda();
      }
      setState(() {
        _busy = false;
        _stale = error is NotFoundException;
        _confirmingEdit = false;
        _error = switch (error) {
          ConflictException() =>
            widget.deleting
                ? 'El horario cambió. Revisa la agenda antes de eliminarlo.'
                : 'El horario se solapa con otro bloque. Ajusta las horas e intenta de nuevo.',
          NotFoundException() => 'Este horario ya no está disponible. Cierra para volver a la agenda.',
          ForbiddenException() =>
            'Tu cuenta no tiene permiso para gestionar este horario.',
          BadRequestException() =>
            'Revisa el día, las horas y el lugar antes de volver a guardar.',
          NetworkException() => 'Se perdió la conexión. Revisa la agenda antes de volver a intentar.',
          _ => 'No se pudo completar el cambio. Revisa la agenda e intenta de nuevo.',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirming = widget.deleting || _confirmingEdit;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        title: Text(
          widget.deleting
              ? 'Eliminar horario'
              : widget.hour == null
              ? 'Agregar horario'
              : 'Editar horario',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final message?)
              Padding(
                padding: EdgeInsets.only(bottom: _stale ? 0 : 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            if (confirming && !_stale) ...[
              Text(
                widget.deleting
                    ? '${widget.hour!.dayName} · ${widget.hour!.startLabel} – ${widget.hour!.endLabel}'
                    : '${OfficeHour.dayLabel(_day!)} · ${_start.text.trim()} – ${_end.text.trim()}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'Las citas futuras que pierdan cobertura se pueden cancelar.',
              ),
            ] else if (!_stale) ...[
              DropdownButtonFormField<int>(
                initialValue: _day,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Día de la semana',
                ),
                items: [
                  for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                    DropdownMenuItem(
                      value: day,
                      child: Text(OfficeHour.dayLabel(day)),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _day = value;
                        _error = null;
                      }),
              ),
              const SizedBox(height: 12),
              _timeField('Inicio', _start),
              const SizedBox(height: 12),
              _timeField('Término', _end),
              const SizedBox(height: 16),
              _locationField(),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy
                ? null
                : _confirmingEdit && !_stale
                ? () => setState(() => _confirmingEdit = false)
                : () => Navigator.of(context).pop(),
            child: Text(
              _stale
                  ? 'Cerrar'
                  : _confirmingEdit
                  ? 'Volver'
                  : 'Cancelar',
            ),
          ),
          if (!_stale)
            FilledButton(
              style: widget.deleting
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    )
                  : null,
              onPressed: _busy ? null : _submit,
              child: Text(
                _busy
                    ? (widget.deleting ? 'Eliminando…' : 'Guardando…')
                    : widget.deleting
                    ? 'Eliminar'
                    : _confirmingEdit
                    ? 'Confirmar cambios'
                    : 'Guardar',
              ),
            ),
        ],
      ),
    );
  }

  Widget _timeField(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        keyboardType: TextInputType.datetime,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: '$label (HH:mm)',
          hintText: '09:00',
        ),
      );

  Widget _locationField() {
    final future = _locations;
    final existing = widget.hour?.structureRefId;
    final existingName = widget.locationName ?? 'Ubicación no disponible';
    if (future == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_structureId != null) Text(existingName),
          OutlinedButton.icon(
            onPressed: _busy ? null : _loadLocations,
            icon: const Icon(Icons.place_outlined),
            label: Text(
              _structureId == null
                  ? 'Elegir lugar (opcional)'
                  : 'Cambiar lugar',
            ),
          ),
          if (_structureId != null)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _structureId = null),
              child: const Text('Quitar lugar'),
            ),
        ],
      );
    }
    return FutureBuilder<Map<String, String>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(semanticsLabel: 'Cargando lugares'),
          );
        }
        if (snapshot.hasError) {
          return OutlinedButton(
            onPressed: _busy ? null : _loadLocations,
            child: const Text('No se cargaron los lugares. Reintentar'),
          );
        }
        final places = {...snapshot.data!};
        if (existing != null) places.putIfAbsent(existing, () => existingName);
        final items = places.entries.toList()
          ..sort((a, b) => a.value.compareTo(b.value));
        return DropdownButtonFormField<String>(
          initialValue: _structureId ?? '',
          isExpanded: true,
          itemHeight: null,
          menuMaxHeight: 280,
          decoration: const InputDecoration(labelText: 'Lugar (opcional)'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Sin lugar')),
            for (final place in items)
              if (place.key.isNotEmpty)
                DropdownMenuItem(
                  value: place.key,
                  child: Text(
                    place.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() {
                  _structureId = value == '' ? null : value;
                }),
        );
      },
    );
  }
}
