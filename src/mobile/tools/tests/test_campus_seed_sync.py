import copy
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('sync', Path(__file__).parents[1] / 'campus_seed_sync.py')
sync = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sync)

class MemoryApi:
    def __init__(self, records):
        self.records = copy.deepcopy(records)
        self.calls = []

    def request(self, method, path, payload=None):
        self.calls.append((method, path))
        kind = path.split('/')[3]
        if method == 'GET':
            return copy.deepcopy(self.records[kind])
        if method == 'POST':
            self.records[kind].append(dict(payload, id='real-' + str(len(self.calls))))
        elif method == 'PUT':
            record = next(x for x in self.records[kind] if x['id'] == path.split('/')[-1])
            record.update(payload)
        else:
            raise AssertionError('Operación destructiva')

class SeedSyncTests(unittest.TestCase):
    def fixture(self):
        snapshot = dict(categories=[], campuses=[dict(id='campus-original', name='Campus Uno', latitude=1, longitude=2, zoom=17, pitch=45, bearing=30)], buildings=[dict(id='edificio-original', campusId='campus-original', name='Diseño', floorsCount=1, latitude=1, longitude=2, photoUrl='foto-existente')], rooms=[], structures=[])
        manifest = dict(categories=[], campuses=[dict(key='c', name='Campus Uno', latitude=1, longitude=2)], buildings=[dict(key='b', campusKey='c', name='DISEÑO', floorsCount=2, latitude=1, longitude=2)], rooms=[dict(buildingKey='b', name='Sala 1', floor=1)], structures=[])
        return manifest, snapshot

    def test_apply_preserves_ids_other_fields_and_second_run_is_unchanged(self):
        manifest, snapshot = self.fixture()
        api = MemoryApi(snapshot)
        _, mapping = sync.synchronize(manifest, snapshot, api)
        self.assertEqual(mapping, dict(c='campus-original', b='edificio-original'))
        self.assertEqual(api.records['buildings'][0]['photoUrl'], 'foto-existente')
        self.assertEqual(api.records['campuses'][0]['zoom'], 17)
        self.assertEqual(api.records['rooms'][0]['buildingId'], 'edificio-original')
        operations, _ = sync.synchronize(manifest, api.records, api)
        self.assertTrue(all(o['action'] == 'unchanged' for o in operations))
        self.assertFalse(any(m == 'DELETE' for m, _ in api.calls))

    def test_preview_does_not_modify_snapshot(self):
        manifest, snapshot = self.fixture()
        before = copy.deepcopy(snapshot)
        sync.synchronize(manifest, snapshot)
        self.assertEqual(before, snapshot)

    def test_ambiguous_name_and_floor_conflict_fail_without_writes(self):
        manifest, snapshot = self.fixture()
        snapshot['buildings'].append(dict(snapshot['buildings'][0], id='otro'))
        with self.assertRaises(ValueError):
            sync.synchronize(manifest, snapshot)
        snapshot['buildings'].pop()
        snapshot['rooms'] = [dict(id='sala', buildingId='edificio-original', name='Sala 1', floor=2)]
        with self.assertRaises(ValueError):
            sync.synchronize(manifest, snapshot)

    def test_source_manifest_counts_are_exact(self):
        import json
        manifest = json.loads(sync.MANIFEST.read_text())
        self.assertEqual([len(manifest[k]) for k in ['categories', 'campuses', 'buildings', 'rooms', 'structures']], [7, 5, 38, 277, 11])
        self.assertEqual(len(manifest['source']['commit']), 40)
        self.assertEqual(len(manifest['source']['sha256']), 64)

if __name__ == '__main__':
    unittest.main()
