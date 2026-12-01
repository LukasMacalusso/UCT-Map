import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../application/navigation/graph_editor_draft.dart';
import '../../../core/network/api_client_provider.dart';
import '../../../data/datasources/campus_remote_ds.dart';
import '../../../data/models/campus_location_dto.dart';
import '../../../data/services/campus_graph_repository.dart';
import '../../../data/services/local_navigation_graph_store.dart';
import '../../../data/services/navigation_survey.dart';
import '../../../domain/entities/app_permission.dart';
import '../../../domain/entities/building.dart';
import '../../../domain/entities/campus.dart';
import '../../../domain/entities/room.dart';
import '../login/session_required_view.dart';
import '../map/campuses/campus_area_registry.dart';
import '../map/widgets/campus_map_view.dart';

/// Prototipo aislado; no publica ni modifica Campus Service.
class NavigationGraphEditorScreen extends StatelessWidget {
  const NavigationGraphEditorScreen({
    super.key,
    this.source,
    this.store,
    this.mapBuilder,
  });
  final CampusRemoteDataSource? source;
  final NavigationGraphStore? store;
  final Widget Function(CampusMapView map)? mapBuilder;
  @override
  Widget build(BuildContext context) => SessionRequiredView(
    permission: AppPermission.manageUsers,
    builder: (_) => _Editor(
      source: source ?? CampusRemoteDataSource(),
      store: store ?? const LocalNavigationGraphStore(),
      mapBuilder: mapBuilder,
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.source, required this.store, this.mapBuilder});
  final CampusRemoteDataSource source;
  final NavigationGraphStore store;
  final Widget Function(CampusMapView map)? mapBuilder;
  @override
  State<_Editor> createState() => _EditorState();
}

enum _Tool { select, add, move, connect, delete }

class _EditorState extends State<_Editor> {
  List<Campus> _campuses = [];
  List<Building> _buildings = [];
  Map<String, Room> _rooms = {};
  Campus? _campus;
  GraphEditorDraft? _draft;
  NavigationSurvey _survey = const NavigationSurvey([], []);
  CampusMapViewState? _map;
  _Tool _tool = _Tool.select;
  String? _node, _edge, _start, _error;
  final _bends = <List<double>>[];
  bool _loading = true,
      _busy = false,
      _active = false,
      _split = false,
      _allowPop = false;
  int _request = 0;
  late final String? _token = ApiClientProvider.session.token;
  List<
    ({
      List<List<double>> coordinates,
      double meters,
      double seconds,
      String detail,
    })
  >
  _routes = [];
  int _selectedRoute = 0;
  bool get _authorized =>
      mounted &&
      _token == ApiClientProvider.session.token &&
      ApiClientProvider.session.isAuthenticated &&
      AppPermission.manageUsers.allows(
        ApiClientProvider.session.currentUser?.role,
      );

  String? _campusAssetsDirectory() {
    if (kIsWeb) return null;
    final current = Directory.current.path;
    final candidates = [
      '$current/assets/navigation/campuses',
      '$current/src/mobile/assets/navigation/campuses',
    ];
    for (final path in candidates) {
      if (Directory(path).existsSync()) return path;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _request++;
    super.dispose();
  }

  void _message(Object text) {
    if (_authorized)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$text')));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_authorized || _busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _message(e);
    } finally {
      if (_authorized) setState(() => _busy = false);
    }
  }

  Future<void> _load([Campus? campus]) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final campuses = await widget.source.getCampuses();
      final selected = campus ?? selectInitialCampus(campuses);
      if (selected == null) throw StateError('No hay campus disponibles.');
      final buildings = await widget.source.getBuildings(selected.id);
      final roomLists = await Future.wait(
        buildings.map((b) => widget.source.getRooms(b.id)),
      );
      final survey = await NavigationSurvey.load(selected.id);
      final draft = await widget.store.readDraft(selected.id);
      final active = await widget.store.readActive(selected.id);
      final bundled = draft == null && active == null
          ? await CampusGraphRepository(localStore: widget.store)
                .load(selected.id)
          : null;
      final value = draft ?? active?.encode() ?? bundled?.encode();
      if (!_authorized || request != _request) return;
      setState(() {
        _campuses = campuses;
        _campus = selected;
        _buildings = buildings;
        _rooms = {for (final room in roomLists.expand((r) => r)) room.id: room};
        _survey = survey;
        _draft = value == null
            ? GraphEditorDraft.empty(selected.id)
            : GraphEditorDraft.fromSource(value);
        _active = active != null;
        _node = null;
        _edge = null;
        _start = null;
        _bends.clear();
        _routes = [];
        _split = false;
        _map = null;
        _loading = false;
      });
    } catch (e) {
      if (_authorized && request == _request)
        setState(() {
          _error = '$e';
          _loading = false;
        });
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ) ??
      false;
  Future<bool> _leave() async =>
      !(_draft?.dirty ?? false) ||
      await _confirm(
        'Cambios sin guardar',
        'Los cambios del borrador se perderán. ¿Continuar?',
      );
  void _change(VoidCallback action) {
    if (!_authorized || _busy || _draft == null) return;
    try {
      setState(() {
        action();
        _routes = [];
        _split = false;
      });
    } catch (e) {
      _message(e);
    }
  }

  void _mapTap(CampusCoordinateDto point) {
    if (_split && _edge != null) {
      _change(() {
        _node = _draft!.splitEdge(_edge!, point.latitude, point.longitude);
        _edge = null;
      });
      return;
    }
    switch (_tool) {
      case _Tool.add:
        _change(() {
          _node = _draft!.addNode(point.latitude, point.longitude);
          _edge = null;
        });
      case _Tool.move:
        if (_node == null) {
          _message('Selecciona primero un nodo.');
          return;
        }
        _change(
          () => _draft!.moveNode(_node!, point.latitude, point.longitude),
        );
      case _Tool.connect:
        if (_start == null) {
          _message('Selecciona el nodo de origen.');
          return;
        }
        _change(() => _bends.add([point.longitude, point.latitude]));
      case _Tool.select || _Tool.delete:
        break;
    }
  }

  void _tapNode(String id) {
    if (_tool == _Tool.delete) {
      _deleteNode(id);
      return;
    }
    if (_tool == _Tool.connect) {
      if (_start == null) {
        _change(() {
          _start = id;
          _node = id;
        });
      } else {
        _change(() {
          _edge = _draft!.connect(_start!, id, geometry: List.of(_bends));
          _start = null;
          _bends.clear();
          _node = null;
        });
      }
      return;
    }
    _change(() {
      _node = id;
      _edge = null;
    });
  }

  void _tapEdge(String id, CampusCoordinateDto point) {
    if (_split ||
        _tool == _Tool.add ||
        _tool == _Tool.move ||
        _tool == _Tool.connect) {
      _mapTap(point);
      return;
    }
    if (_tool == _Tool.delete) {
      _deleteEdge(id);
      return;
    }
    _change(() {
      _edge = id;
      _node = null;
    });
  }

  Future<void> _deleteNode(String id) async {
    final count = _draft!.edges
        .where((e) => e['from'] == id || e['to'] == id)
        .length;
    if (await _confirm(
      'Eliminar nodo',
      'También se eliminarán sus $count conexiones y los accesos asociados.',
    )) {
      _change(() {
        _draft!.deleteNode(id);
        _node = null;
        _start = null;
        _bends.clear();
      });
    }
  }

  Future<void> _deleteEdge(String id) async {
    if (await _confirm('Eliminar conexión', 'Se conservarán sus nodos.'))
      _change(() {
        _draft!.deleteEdge(id);
        _edge = null;
      });
  }

  String _geoJson() {
    final draft = _draft!;
    final data = draft.navigation;
    final features = <Map<String, dynamic>>[];
    void add(
      String type,
      dynamic coordinates,
      Map<String, dynamic> properties,
    ) => features.add({
      'type': 'Feature',
      'properties': properties,
      'geometry': {'type': type, 'coordinates': coordinates},
    });
    if (_survey.boundary.isNotEmpty)
      add('LineString', _survey.boundary, {'kind': 'boundary'});
    for (final edge in data.graph.edges) {
      final a = data.graph.nodes[edge.from]!, b = data.graph.nodes[edge.to]!;
      add(
        'LineString',
        [
          [a.longitude, a.latitude],
          ...edge.geometry,
          [b.longitude, b.latitude],
        ],
        {
          'kind': 'edge',
          'id': edge.id,
          'enabled': edge.enabled,
          'selected': edge.id == _edge,
        },
      );
    }
    if (_start != null && _bends.isNotEmpty) {
      final a = data.graph.nodes[_start]!;
      add(
        'LineString',
        [
          [a.longitude, a.latitude],
          ..._bends,
        ],
        {'kind': 'edge', 'id': 'pending', 'enabled': true, 'selected': true},
      );
    }
    for (final node in data.graph.nodes.values) {
      add(
        'Point',
        [node.longitude, node.latitude],
        {
          'kind': 'node',
          'id': node.id,
          'type': node.type,
          'name': node.name ?? '',
          'selected': node.id == _node || node.id == _start,
        },
      );
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  Future<void> _addBuildingReference() async {
    final building = await showDialog<Building>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Referencia central del edificio'),
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Usa las coordenadas de Campus. La referencia selecciona sus accesos reales; no es un camino interior.',
            ),
          ),
          for (final b in _buildings)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, b),
              child: Text(b.name),
            ),
        ],
      ),
    );
    if (building == null || !_authorized) return;
    _change(() => _node = _draft!.addBuildingReference(building));
  }

  Future<void> _editNode() async {
    final id = _node;
    if (id == null) return;
    final node = _draft!.navigation.graph.nodes[id]!;
    if (node.type == 'buildingReference') {
      _message(
        'Referencia de Campus: conserva su posición. Crea nodos en cada puerta, edítalos como Acceso de edificio y selecciona este mismo edificio. Para probar la ruta puedes elegir la referencia como origen o destino.',
      );
      return;
    }
    final access = _draft!.navigation.accesses
        .where((a) => a.nodeId == id)
        .firstOrNull;
    final name = TextEditingController(text: node.name ?? '');
    final floor = TextEditingController(text: node.floor?.toString() ?? '');
    var type = node.type, buildingId = node.buildingId, roomId = node.roomId;
    var kind = access?.kind ?? 'secondary';
    var enter = access?.canEnter ?? true,
        exit = access?.canExit ?? true,
        enabled = access?.enabled ?? true,
        accessible = access?.accessible ?? false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Propiedades del nodo'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${node.latitude.toStringAsFixed(7)}, ${node.longitude.toStringAsFixed(7)}',
                  ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'Nombre opcional',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de nodo',
                    ),
                    isExpanded: true,
                    items: editorNodeTypes.entries
                        .where((e) => e.key != 'buildingReference')
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => update(() => type = v!),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _buildings.any((b) => b.id == buildingId)
                        ? buildingId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Edificio de Campus Service',
                    ),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Sin edificio'),
                      ),
                      for (final b in _buildings)
                        DropdownMenuItem(
                          value: b.id,
                          child: Text(b.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      buildingId = v;
                      roomId = null;
                    }),
                  ),
                  DropdownButtonFormField<String>(
                    key: ValueKey(buildingId),
                    initialValue: _rooms[roomId]?.buildingId == buildingId
                        ? roomId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Sala real (opcional)',
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Sin sala'),
                      ),
                      for (final r in _rooms.values.where(
                        (r) => r.buildingId == buildingId,
                      ))
                        DropdownMenuItem(
                          value: r.id,
                          child: Text(
                            '${r.name} · piso ${r.floor}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      roomId = v;
                      if (v != null) floor.text = _rooms[v]!.floor.toString();
                    }),
                  ),
                  TextField(
                    controller: floor,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Piso (solo si se conoce)',
                    ),
                  ),
                  if (type == 'buildingEntrance') ...[
                    DropdownButtonFormField<String>(
                      initialValue: kind,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de acceso',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'main',
                          child: Text('Principal'),
                        ),
                        DropdownMenuItem(
                          value: 'secondary',
                          child: Text('Secundario'),
                        ),
                        DropdownMenuItem(
                          value: 'accessible',
                          child: Text('Accesible'),
                        ),
                      ],
                      onChanged: (v) => update(() => kind = v!),
                    ),
                    SwitchListTile(
                      title: const Text('Permite entrar'),
                      value: enter,
                      onChanged: (v) => update(() => enter = v),
                    ),
                    SwitchListTile(
                      title: const Text('Permite salir'),
                      value: exit,
                      onChanged: (v) => update(() => exit = v),
                    ),
                    SwitchListTile(
                      title: const Text('Acceso habilitado'),
                      value: enabled,
                      onChanged: (v) => update(() => enabled = v),
                    ),
                    SwitchListTile(
                      title: const Text('Accesibilidad verificada'),
                      value: accessible,
                      onChanged: (v) => update(() => accessible = v),
                    ),
                  ],
                  const Text(
                    'Asociar un edificio no utiliza su centro: la coordenada del nodo debe ser su acceso real.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (type == 'buildingEntrance' && buildingId == null) {
                  _message('Selecciona un edificio real.');
                  return;
                }
                if (type == 'room' && roomId == null) {
                  _message('Selecciona una sala real.');
                  return;
                }
                if (floor.text.trim().isNotEmpty &&
                    int.tryParse(floor.text.trim()) == null) {
                  _message('El piso debe ser entero.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true)
      _change(
        () => _draft!.updateNode(
          id,
          {
            'name': name.text.trim().isEmpty ? null : name.text.trim(),
            'type': type,
            'buildingId': buildingId,
            'roomId': roomId,
            'floor': roomId != null
                ? _rooms[roomId]!.floor
                : int.tryParse(floor.text.trim()),
            'accessible': accessible,
          },
          access: type == 'buildingEntrance'
              ? {
                  'name': name.text.trim().isEmpty
                      ? 'Acceso de ${_buildings.firstWhere((b) => b.id == buildingId).name}'
                      : name.text.trim(),
                  'kind': kind,
                  'canEnter': enter,
                  'canExit': exit,
                  'enabled': enabled,
                  'accessible': accessible,
                }
              : null,
        ),
      );
    // Los controladores pertenecen a la ruta del diálogo; se liberan tras su transición.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    floor.dispose();
  }

  Future<void> _editEdge() async {
    final id = _edge;
    if (id == null) return;
    final edge = _draft!.navigation.graph.edges.firstWhere((e) => e.id == id);
    var type = edge.type,
        enabled = edge.enabled,
        accessible = edge.accessible,
        bidirectional = edge.bidirectional;
    final description = TextEditingController(text: edge.description ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Propiedades del camino'),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${edge.costMeters.toStringAsFixed(1)} m · calculados según la geometría',
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    isExpanded: true,
                    items: editorEdgeTypes.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => update(() => type = v!),
                  ),
                  SwitchListTile(
                    title: const Text('Bidireccional'),
                    subtitle: const Text('Desactivado: solo origen → destino'),
                    value: bidirectional,
                    onChanged: (v) => update(() => bidirectional = v),
                  ),
                  SwitchListTile(
                    title: const Text('Camino habilitado'),
                    value: enabled,
                    onChanged: (v) => update(() => enabled = v),
                  ),
                  SwitchListTile(
                    title: const Text('Accesibilidad verificada'),
                    value: accessible,
                    onChanged: (v) => update(() => accessible = v),
                  ),
                  TextField(
                    controller: description,
                    decoration: const InputDecoration(
                      labelText: 'Descripción o restricción informativa',
                    ),
                  ),
                  const Text(
                    'Una restricción que impida transitar requiere deshabilitar el tramo. No basta con escribirla.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true)
      _change(
        () => _draft!.updateEdge(id, {
          'type': type,
          'enabled': enabled,
          'accessible': accessible,
          'bidirectional': bidirectional,
          'description': description.text.trim(),
        }),
      );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    description.dispose();
  }

  GraphValidation _validate() => _draft!.validate(
    buildingIds: _buildings.map((b) => b.id).toSet(),
    rooms: _rooms,
    boundary: _survey.boundary,
    water: _survey.water,
  );
  Future<void> _validation({bool activate = false}) async {
    final report = _validate();
    final snapshot = _draft!.encode();
    final campusId = _campus!.id;
    var verified = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            activate
                ? 'Validar y activar en este dispositivo'
                : 'Validación del grafo',
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${report.errors.length} errores · ${report.warnings.length} advertencias',
                  ),
                  for (final error in report.errors)
                    ListTile(
                      leading: const Icon(Icons.error_outline),
                      title: Text(error),
                    ),
                  for (final warning in report.warnings)
                    ListTile(
                      leading: const Icon(Icons.warning_amber),
                      title: Text(warning),
                    ),
                  const Text(
                    'La validación geométrica no reconoce muros, barreras ni horarios. Revisa personalmente cada tramo y acceso. La activación es local; otros dispositivos no recibirán cambios.',
                  ),
                  if (activate)
                    CheckboxListTile(
                      value: verified,
                      onChanged: (v) => update(() => verified = v ?? false),
                      title: const Text(
                        'Verifiqué que los caminos y accesos son reales, transitables y están correctamente ubicados.',
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cerrar'),
            ),
            if (activate)
              FilledButton(
                onPressed: report.canActivate && verified
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: const Text('Activar localmente'),
              ),
          ],
        ),
      ),
    );
    if (accepted == true && _authorized)
      await _run(() async {
        await widget.store.activate(
          campusId,
          snapshot,
          validation: report,
          verifiedByUser: verified,
        );
        if (_authorized) setState(() => _active = true);
        _message(
          'Grafo activado únicamente en este dispositivo. El borrador sigue separado.',
        );
      });
  }

  Future<void> _files(String action) => _run(() async {
    final draft = _draft!;
    final campusId = draft.campusId;
    if (action == 'save') {
      final snapshot = draft.encode();
      await widget.store.saveDraft(campusId, snapshot);
      if (_authorized && identical(draft, _draft)) {
        setState(draft.markSaved);
        _message('Borrador guardado localmente.');
      }
    } else if (action == 'export') {
      final snapshot = draft.encode();
      final result = await FilePicker.saveFile(
        dialogTitle:
            'Guardar grafo del campus (reemplaza el archivo existente)',
        initialDirectory: _campusAssetsDirectory(),
        fileName: 'campus_$campusId.json',
        bytes: Uint8List.fromList(utf8.encode(snapshot)),
        mimeType: 'application/json',
      );
      if (result != null) {
        await widget.store.saveDraft(campusId, snapshot);
        if (_authorized && identical(draft, _draft)) {
          setState(draft.markSaved);
        }
        _message(
          'Grafo guardado como campus_$campusId.json. Si elegiste assets/navigation/campuses, reemplaza el grafo del proyecto; reinicia Flutter para cargar el asset actualizado.',
        );
      }
    } else if (action == 'import') {
      if (!await _leave() || !_authorized) return;
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      if ((await file.length() ?? 5 * 1024 * 1024 + 1) > 5 * 1024 * 1024)
        throw const FormatException('El archivo supera 5 MB.');
      final source = utf8.decode(await file.readAsBytes());
      if (!_authorized || !identical(draft, _draft)) return;
      setState(() {
        draft.importSource(source);
        _node = null;
        _edge = null;
        _start = null;
        _bends.clear();
        _split = false;
        _routes = [];
      });
      _message(
        'Archivo importado como borrador. Revisa, guarda y activa explícitamente.',
      );
    }
  });
  Future<void> _preview() async {
    final data = _draft!.navigation;
    if (data.graph.nodes.length < 2) {
      _message('Crea al menos dos nodos.');
      return;
    }
    var buildingMode = false, accessible = false;
    String? from, to;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Probar recorrido'),
          content: SizedBox(
            width: 450,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Entre edificios (hasta 3 alternativas)'),
                    value: buildingMode,
                    onChanged: (v) => update(() {
                      buildingMode = v;
                      from = null;
                      to = null;
                    }),
                  ),
                  for (final origin in [true, false])
                    DropdownButtonFormField<String>(
                      key: ValueKey('$buildingMode-$origin'),
                      initialValue: origin ? from : to,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: origin ? 'Origen' : 'Destino',
                      ),
                      items: buildingMode
                          ? [
                              for (final b in _buildings)
                                DropdownMenuItem(
                                  value: b.id,
                                  child: Text(
                                    b.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ]
                          : [
                              for (final n in data.graph.nodes.values)
                                DropdownMenuItem(
                                  value: n.id,
                                  child: Text(
                                    n.name ??
                                        '${editorNodeTypes[n.type]} · ${data.graph.nodes.keys.toList().indexOf(n.id) + 1}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                      onChanged: (v) => update(() {
                        if (origin) {
                          from = v;
                        } else {
                          to = v;
                        }
                      }),
                    ),
                  SwitchListTile(
                    title: const Text('Solo accesibilidad confirmada'),
                    value: accessible,
                    onChanged: (v) => update(() => accessible = v),
                  ),
                  const Text(
                    'La prueba utiliza el borrador. No modifica el grafo activo ni publica rutas.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: from != null && to != null
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('Calcular'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !_authorized) return;
    try {
      final routes =
          <
            ({
              List<List<double>> coordinates,
              double meters,
              double seconds,
              String detail,
            })
          >[];
      if (buildingMode) {
        final result = data.alternativesBetweenBuildings(
          from!,
          to!,
          accessibleOnly: accessible,
        );
        for (final route in result.routes) {
          routes.add((
            coordinates: route.accessRoute.route.coordinates,
            meters: route.accessRoute.route.distanceMeters,
            seconds: route.durationSeconds,
            detail:
                '${route.accessRoute.origin.name} → ${route.accessRoute.destination.name} · recorrido entre accesos; sin navegación interior',
          ));
        }
        if (result.truncated)
          _message(
            'Búsqueda limitada: las alternativas encontradas pueden no ser exhaustivas.',
          );
      } else {
        final result = data.previewNodeRoutes(
          from!,
          to!,
          accessibleOnly: accessible,
        );
        for (final route in result.routes) {
          routes.add((
            coordinates: route.route.coordinates,
            meters: route.route.distanceMeters,
            seconds: route.durationSeconds,
            detail: 'Camino verificado entre nodos o accesos reales; la referencia no agrega un tramo interior.',
          ));
        }
        if (result.truncated)
          _message('Se alcanzó el límite de búsqueda de alternativas.');
      }
      setState(() {
        _routes = routes;
        _selectedRoute = 0;
      });
      if (routes.isEmpty) {
        _message('No existe una ruta válida con estas restricciones.');
      } else {
        _map?.fitRoute(routes.first.coordinates);
      }
    } catch (e) {
      _message(e);
    }
  }

  Future<void> _list() async {
    final selected = await showModalBottomSheet<({bool node, String id})>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .65,
          child: ListView(
            children: [
              const ListTile(
                title: Text('Nodos y conexiones'),
                subtitle: Text(
                  'Permite seleccionar nodos superpuestos de distintos pisos.',
                ),
              ),
              for (final n in _draft!.navigation.graph.nodes.values)
                ListTile(
                  leading: const Icon(Icons.circle_outlined),
                  title: Text(n.name ?? editorNodeTypes[n.type] ?? n.type),
                  subtitle: Text(
                    '${n.latitude.toStringAsFixed(6)}, ${n.longitude.toStringAsFixed(6)}${n.floor == null ? '' : ' · piso ${n.floor}'}',
                  ),
                  onTap: () => Navigator.pop(ctx, (node: true, id: n.id)),
                ),
              for (final e in _draft!.navigation.graph.edges)
                ListTile(
                  leading: const Icon(Icons.timeline),
                  title: Text(
                    '${e.description?.trim().isNotEmpty == true ? e.description : editorEdgeTypes[e.type]} · ${e.costMeters.toStringAsFixed(1)} m',
                  ),
                  subtitle: Text(
                    '${_draft!.navigation.graph.nodes[e.from]!.name ?? e.from} ${e.bidirectional ? '↔' : '→'} ${_draft!.navigation.graph.nodes[e.to]!.name ?? e.to} · ${e.enabled ? 'Habilitado' : 'Inactivo'}',
                  ),
                  onTap: () => Navigator.pop(ctx, (node: false, id: e.id!)),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null)
      _change(() {
        _tool = _Tool.select;
        _start = null;
        _bends.clear();
        _node = selected.node ? selected.id : null;
        _edge = selected.node ? null : selected.id;
      });
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return PopScope(
      canPop: _allowPop || !(draft?.dirty ?? false),
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop && await _leave() && context.mounted) {
          setState(() => _allowPop = true);
          await WidgetsBinding.instance.endOfFrame;
          if (context.mounted) Navigator.of(context).pop(result);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Editor de rutas (Beta)'),
          actions: [
            IconButton(
              tooltip: 'Alternar 2D/3D',
              onPressed: () => _map?.toggleDimension(),
              icon: const Icon(Icons.view_in_ar),
            ),
            IconButton(
              tooltip: 'Deshacer',
              onPressed: !_busy && (draft?.canUndo ?? false)
                  ? () => _change(() {
                      draft!.undo();
                      _node = null;
                      _edge = null;
                      _start = null;
                      _bends.clear();
                    })
                  : null,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Rehacer',
              onPressed: !_busy && (draft?.canRedo ?? false)
                  ? () => _change(() {
                      draft!.redo();
                      _node = null;
                      _edge = null;
                    })
                  : null,
              icon: const Icon(Icons.redo),
            ),
            PopupMenuButton<String>(
              enabled: draft != null && !_busy && !_loading,
              onSelected: (action) {
                if ({'save', 'import', 'export'}.contains(action)) {
                  _files(action);
                } else if (action == 'reference') {
                  _addBuildingReference();
                } else if (action == 'validate') {
                  _validation();
                } else if (action == 'activate') {
                  _validation(activate: true);
                } else if (action == 'list') {
                  _list();
                } else if (action == 'deactivate') {
                  _run(() async {
                    if (await _confirm(
                      'Desactivar red local',
                      'La navegación volverá a los assets oficiales o a rutas aproximadas del proveedor.',
                    )) {
                      await widget.store.deactivate(_campus!.id);
                      if (_authorized) setState(() => _active = false);
                    }
                  });
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'reference',
                  child: Text('Añadir referencia de edificio'),
                ),
                const PopupMenuItem(
                  value: 'save',
                  child: Text('Guardar borrador'),
                ),
                const PopupMenuItem(
                  value: 'import',
                  child: Text('Importar JSON'),
                ),
                const PopupMenuItem(
                  value: 'export',
                  child: Text('Exportar grafo a JSON'),
                ),
                const PopupMenuItem(
                  value: 'list',
                  child: Text('Lista de nodos y caminos'),
                ),
                const PopupMenuItem(
                  value: 'validate',
                  child: Text('Validar grafo'),
                ),
                const PopupMenuItem(
                  value: 'activate',
                  child: Text('Validar y activar localmente'),
                ),
                if (_active)
                  const PopupMenuItem(
                    value: 'deactivate',
                    child: Text('Desactivar red local'),
                  ),
              ],
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!),
                    FilledButton(
                      onPressed: () => _load(_campus),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              )
            : draft == null
            ? const Center(child: Text('Sin campus'))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: _campus!.id,
                            items: [
                              for (final c in _campuses)
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Text(
                                    c.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (id) async {
                                    if (id != null &&
                                        id != _campus!.id &&
                                        await _leave() &&
                                        _authorized)
                                      _load(
                                        _campuses.firstWhere((c) => c.id == id),
                                      );
                                  },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Guardar borrador',
                          onPressed: _busy ? null : () => _files('save'),
                          icon: const Icon(Icons.save_outlined),
                        ),
                        IconButton(
                          tooltip: 'Probar recorrido',
                          onPressed: _busy ? null : _preview,
                          icon: const Icon(Icons.route),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${draft.nodes.length} nodos · ${draft.edges.length} caminos · ${draft.dirty ? 'borrador sin guardar' : 'borrador guardado'}${_active ? ' · red local activa' : ''}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const Text(
                    'Solo este dispositivo. Dibuja únicamente recorridos verificados.',
                    style: TextStyle(fontSize: 12),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in [
                          (_Tool.select, Icons.touch_app, 'Seleccionar'),
                          (_Tool.add, Icons.add_location_alt, 'Añadir'),
                          (_Tool.move, Icons.open_with, 'Mover'),
                          (_Tool.connect, Icons.polyline, 'Conectar'),
                          (_Tool.delete, Icons.delete_outline, 'Eliminar'),
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ChoiceChip(
                              label: Text(entry.$3),
                              avatar: Icon(entry.$2, size: 18),
                              selected: _tool == entry.$1,
                              onSelected: _busy
                                  ? null
                                  : (_) => setState(() {
                                      _tool = entry.$1;
                                      _start = null;
                                      _bends.clear();
                                      _split = false;
                                    }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      _split
                          ? 'Pulsa cerca del interior del camino para dividirlo.'
                          : switch (_tool) {
                              _Tool.select => 'Pulsa un nodo o camino para editar sus propiedades.',
                              _Tool.add => 'Pulsa el mapa para crear un nodo con coordenadas reales.',
                              _Tool.move =>
                                'Selecciona un nodo y pulsa su nueva posición.',
                              _Tool.connect =>
                                _start == null
                                    ? 'Selecciona el nodo inicial.'
                                    : 'Pulsa puntos intermedios del recorrido y luego el nodo final (${_bends.length} puntos).',
                              _Tool.delete => 'Pulsa el nodo o conexión que quieres eliminar.',
                            },
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final map = CampusMapView(
                          key: ValueKey(_campus!.id),
                          campus: _campus,
                          buildings: _buildings,
                          structures: const [],
                          onCampusTap: (_) {},
                          onBuildingTap: (_, _) {},
                          onStructureTap: (_) {},
                          editorGeoJson: _geoJson(),
                          onEditorMapTap: _mapTap,
                          onEditorNodeTap: _tapNode,
                          onEditorEdgeTap: _tapEdge,
                          onReady: (state) => _map = state,
                          routeCoordinates: _routes.isEmpty
                              ? null
                              : _routes[_selectedRoute].coordinates,
                          alternativeRouteCoordinates: [
                            for (var i = 0; i < _routes.length; i++)
                              if (i != _selectedRoute) _routes[i].coordinates,
                          ],
                        );
                        return widget.mapBuilder?.call(map) ?? map;
                      },
                    ),
                  ),
                  if (_node != null || _edge != null)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (_node != null)
                              Text(
                                _draft!.navigation.graph.nodes[_node]?.name ??
                                    'Nodo seleccionado',
                              ),
                            if (_edge != null)
                              Text(
                                '${_draft!.navigation.graph.edges.where((e) => e.id == _edge).firstOrNull?.costMeters.toStringAsFixed(1) ?? ""} m',
                              ),
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : (_node != null ? _editNode : _editEdge),
                              icon: const Icon(Icons.edit),
                              label: const Text('Propiedades'),
                            ),
                            if (_edge != null)
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() => _split = true),
                                child: const Text('Dividir camino'),
                              ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _node != null
                                        ? _deleteNode(_node!)
                                        : _deleteEdge(_edge!),
                              child: const Text('Eliminar'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_routes.isNotEmpty)
                    SafeArea(
                      top: false,
                      child: Column(
                        children: [
                          Wrap(
                            children: [
                              for (var i = 0; i < _routes.length; i++)
                                Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: ChoiceChip(
                                    label: Text(
                                      '${i + 1}: ${_routes[i].meters.round()} m · ${(_routes[i].seconds / 60).toStringAsFixed(1)} min',
                                    ),
                                    selected: i == _selectedRoute,
                                    onSelected: (_) =>
                                        setState(() => _selectedRoute = i),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            _routes[_selectedRoute].detail,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
