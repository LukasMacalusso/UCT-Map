import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/graph_editor_draft.dart';
import 'package:uct_map/data/services/local_navigation_graph_store.dart';
import 'package:uct_map/data/services/campus_graph_repository.dart';

import 'campus_graph_repository_test.dart' show MemoryBundle;
import 'graph_editor_draft_test.dart' show example, boundary;

void main() {
  test('borrador persiste al reiniciar sin afectar la red activa; activación explícita', () async {
    final memory = <String, String>{};
    LocalNavigationGraphStore store() => LocalNavigationGraphStore(
      readValue: (k) async => memory[k],
      writeValue: (k, v) async {
        memory[k] = v;
      },
      deleteValue: (k) async {
        memory.remove(k);
      },
      canWrite: () => true,
    );
    final d = example(), s = store();
    await s.saveDraft('c', d.encode());
    expect(await store().readDraft('c'), d.encode());
    expect(await store().readActive('c'), isNull);
    final report = d.validate(
      buildingIds: {'3', '10'},
      rooms: {},
      boundary: boundary,
    );
    await expectLater(
      s.activate('c', d.encode(), validation: report, verifiedByUser: false),
      throwsStateError,
    );
    await expectLater(
      s.activate(
        'c',
        d.encode(),
        validation: GraphValidation(['error'], []),
        verifiedByUser: true,
      ),
      throwsStateError,
    );
    await s.activate('c', d.encode(), validation: report, verifiedByUser: true);
    final oldActive = (await s.readActive('c'))!.encode();
    d.deleteEdge(d.edges.first['id'] as String);
    await s.saveDraft('c', d.encode());
    expect((await store().readActive('c'))!.encode(), oldActive);
    expect(await store().readActive('other'), isNull);
    final repository = CampusGraphRepository(
      localStore: store(),
      bundle: MemoryBundle({
        'assets/navigation/campuses/registry.json': '{"campuses":{}}',
      }),
    );
    expect((await repository.load('c'))!.graph.edges, hasLength(1));
    await s.deactivate('c');
    expect(await repository.load('c'), isNull);
  });
  test(
    'rechaza escritura sin permiso, campus ajeno y activación corrupta',
    () async {
      final memory = <String, String>{};
      var authorized = true;
      final s = LocalNavigationGraphStore(
        readValue: (k) async => memory[k],
        writeValue: (k, v) async {
          memory[k] = v;
        },
        canWrite: () => authorized,
      );
      final d = example();
      await expectLater(
        s.saveDraft('other', d.encode()),
        throwsFormatException,
      );
      authorized = false;
      await expectLater(s.saveDraft('c', d.encode()), throwsStateError);
      await expectLater(s.deactivate('c'), throwsStateError);
      expect(memory, isEmpty);
      memory['uct_navigation_v1_active_c'] = jsonEncode({
        'verifiedByUser': false,
      });
      final repository = CampusGraphRepository(
        localStore: s,
        bundle: MemoryBundle({
          'assets/navigation/campuses/registry.json': '{"campuses":{}}',
        }),
      );
      await expectLater(repository.load('c'), throwsFormatException);
    },
  );
  test('fallo al escribir conserva la versión activada anterior', () async {
    final d = example();
    String? value;
    var fail = false;
    final s = LocalNavigationGraphStore(
      readValue: (_) async => value,
      writeValue: (_, v) async {
        if (fail) throw StateError('Disco lleno');
        value = v;
      },
      canWrite: () => true,
    );
    final report = d.validate(
      buildingIds: {'3', '10'},
      rooms: {},
      boundary: boundary,
    );
    await s.activate('c', d.encode(), validation: report, verifiedByUser: true);
    final before = value;
    fail = true;
    await expectLater(
      s.activate('c', d.encode(), validation: report, verifiedByUser: true),
      throwsStateError,
    );
    expect(value, before);
  });
}
