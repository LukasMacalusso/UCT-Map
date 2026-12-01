import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../application/navigation/campus_navigation.dart';
import '../../application/navigation/graph_editor_draft.dart';
import '../../core/network/api_client_provider.dart';
import '../../domain/entities/app_permission.dart';

abstract interface class NavigationGraphStore {
  Future<String?> readDraft(String campusId);
  Future<void> saveDraft(String campusId, String source);
  Future<CampusNavigationData?> readActive(String campusId);
  Future<void> activate(
    String campusId,
    String source, {
    required GraphValidation validation,
    required bool verifiedByUser,
  });
  Future<void> deactivate(String campusId);
}

class NavigationGraphUpdates extends ChangeNotifier {
  String? campusId;
  void changed(String id) {
    campusId = id;
    notifyListeners();
  }
}

/// Una activación solo afecta este dispositivo/origen web. No publica en TI2.
class LocalNavigationGraphStore implements NavigationGraphStore {
  const LocalNavigationGraphStore({
    this.readValue,
    this.writeValue,
    this.deleteValue,
    this.canWrite,
  });
  final Future<String?> Function(String key)? readValue;
  final Future<void> Function(String key, String value)? writeValue;
  final Future<void> Function(String key)? deleteValue;
  final bool Function()? canWrite;
  static final updates = NavigationGraphUpdates();
  static const _storage = FlutterSecureStorage();
  String _key(String campusId, String kind) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,120}$').hasMatch(campusId))
      throw const FormatException('Campus inválido');
    return 'uct_navigation_v1_${kind}_$campusId';
  }

  void _authorize() {
    if (!(canWrite?.call() ??
        (ApiClientProvider.session.isAuthenticated &&
            AppPermission.manageUsers.allows(
              ApiClientProvider.session.currentUser?.role,
            )))) {
      throw StateError('Solo un Administrador puede editar o activar grafos');
    }
  }

  Future<String?> _read(String key) async {
    try {
      return await (readValue?.call(key) ?? _storage.read(key: key));
    } on MissingPluginException {
      return null;
    } // Permite assets en plataformas sin plugin.
  }

  Future<void> _write(String key, String value) =>
      writeValue?.call(key, value) ?? _storage.write(key: key, value: value);
  @override
  Future<String?> readDraft(String campusId) => _read(_key(campusId, 'draft'));
  @override
  Future<void> saveDraft(String campusId, String source) async {
    _authorize();
    final data = GraphEditorDraft.fromSource(source);
    if (data.campusId != campusId)
      throw const FormatException('Campus diferente');
    await _write(_key(campusId, 'draft'), data.encode());
  }

  @override
  Future<CampusNavigationData?> readActive(String campusId) async {
    final source = await _read(_key(campusId, 'active'));
    if (source == null) return null;
    final raw = jsonDecode(source) as Map<String, dynamic>;
    if (raw['verifiedByUser'] != true)
      throw const FormatException(
        'La red local no tiene confirmación de revisión',
      );
    final data = CampusNavigationData.decode(source);
    if (data.campusId != campusId)
      throw const FormatException('Campus diferente en la red local');
    return data;
  }

  @override
  Future<void> activate(
    String campusId,
    String source, {
    required GraphValidation validation,
    required bool verifiedByUser,
  }) async {
    _authorize();
    if (!verifiedByUser || !validation.canActivate)
      throw StateError(
        'Revisa los errores y confirma los caminos antes de activar',
      );
    final draft = GraphEditorDraft.fromSource(source);
    if (draft.campusId != campusId)
      throw const FormatException('Campus diferente');
    final data = draft.navigation;
    if (data.graph.nodes.length < 2 ||
        !data.graph.edges.any((e) => e.enabled) ||
        !data.accesses.any((a) => a.enabled && (a.canEnter || a.canExit)))
      throw const FormatException(
        'La red no contiene caminos y accesos suficientes',
      );
    final raw = jsonDecode(draft.encode()) as Map<String, dynamic>;
    raw['verifiedByUser'] = true;
    raw['activatedAt'] = DateTime.now().toUtc().toIso8601String();
    _authorize();
    await _write(_key(campusId, 'active'), jsonEncode(raw));
    updates.changed(campusId);
  }

  @override
  Future<void> deactivate(String campusId) async {
    _authorize();
    final key = _key(campusId, 'active');
    await (deleteValue?.call(key) ?? _storage.delete(key: key));
    updates.changed(campusId);
  }
}
