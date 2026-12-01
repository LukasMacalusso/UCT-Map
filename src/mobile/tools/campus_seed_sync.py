#!/usr/bin/env python3
"""Catálogo TI2 por API. Solo --apply escribe datos; nunca elimina registros."""
import argparse
import datetime as dt
import getpass
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

MOBILE = Path(__file__).resolve().parents[1]
REPO = MOBILE.parents[1]
SOURCE = 'src/backend/Services/Campus/Campus.Infrastructure/Persistence/CampusDbContextSeed.cs'
MANIFEST = MOBILE / 'tools/data/campus_seed_main.json'


def norm(value):
    return ' '.join(''.join(c for c in unicodedata.normalize('NFKD', value) if not unicodedata.combining(c)).casefold().split())


def extract(ref='origin/main'):
    source = subprocess.check_output(['git', 'show', f'{ref}:{SOURCE}'], cwd=REPO, text=True)
    commit = subprocess.check_output(['git', 'rev-parse', ref], cwd=REPO, text=True).strip()
    categories = []
    for key, name, icon, description, order in re.findall(r'var\s+(\w+)\s*=\s*new Category\("([^"]*)",\s*"([^"]*)",\s*"([^"]*)",\s*(\d+)\)', source):
        categories.append(dict(key=key, name=name, icon=icon, description=description, order=int(order)))
    campuses = []
    for key, name, address, lat, lon in re.findall(r'var\s+(\w+)\s*=\s*new CampusEntity\(\s*"([^"]*)",\s*"([^"]*)",\s*new Coordinate\(([-\d.]+),\s*([-\d.]+)\)', source):
        campuses.append(dict(key=key, name=name, address=address, latitude=float(lat), longitude=float(lon)))
    times = {k: f'{int(h):02}:{int(m):02}:00' for k, h, m in re.findall(r'var\s+(\w+)\s*=\s*new TimeOnly\((\d+),\s*(\d+)\)', source)}
    buildings = []
    pattern = r'var\s+(\w+)\s*=\s*new Building\(\s*"([^"]*)",\s*(\d+),\s*new Coordinate\(([-\d.]+),\s*([-\d.]+)\),\s*(\w+),\s*(\w+),\s*(\w+),\s*(\w+)\s*\)'
    for key, name, floors, lat, lon, campus, category, start, end in re.findall(pattern, source):
        buildings.append(dict(key=key, name=name, floorsCount=int(floors), latitude=float(lat), longitude=float(lon), campusKey=campus, categoryKey=category, openTime=times[start], closeTime=times[end]))
    rooms = []
    for building, body in re.findall(r'AddRooms\((\w+)\s*,([\s\S]*?)\n\s*\);', source):
        for name, floor in re.findall(r'\("([^"]+)",\s*(\d+)\)', body):
            rooms.append(dict(name=name, floor=int(floor), buildingKey=building))
    structures = []
    for name, lat, lon, campus, category in re.findall(r'new StructureEntity\("([^"]*)",\s*new Coordinate\(([-\d.]+),\s*([-\d.]+)\),\s*(\w+),\s*(\w+)\)', source):
        structures.append(dict(name=name, latitude=float(lat), longitude=float(lon), campusKey=campus, categoryKey=category))
    data = dict(formatVersion=1, source=dict(commit=commit, path=SOURCE, sha256=hashlib.sha256(source.encode()).hexdigest()), categories=categories, campuses=campuses, buildings=buildings, rooms=rooms, structures=structures)
    counts = [len(data[k]) for k in ['categories', 'campuses', 'buildings', 'rooms', 'structures']]
    if counts != [7, 5, 38, 277, 11]:
        raise ValueError(f'El seed cambió o hay expresiones no admitidas: {counts}; requiere revisión.')
    return data


class Api:
    def __init__(self, base, token=None):
        self.base = base.rstrip('/')
        self.token = token

    def request(self, method, path, payload=None):
        headers = {'Content-Type': 'application/json'}
        if self.token:
            headers['Authorization'] = 'Bearer ' + self.token
        req = urllib.request.Request(self.base + path, data=None if payload is None else json.dumps(payload).encode(), headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=20) as response:
                body = response.read()
                return json.loads(body) if body else None
        except urllib.error.HTTPError as error:
            # No mostrar cabeceras, tokens ni cuerpos de error potencialmente sensibles.
            raise RuntimeError(f'{method} {path}: HTTP {error.code}') from None

    def snapshot(self):
        return {k: self.request('GET', '/api/campus/' + k) for k in ['categories', 'campuses', 'buildings', 'structures', 'rooms']}


def unique(items, name, scope=None):
    found = [x for x in items if norm(x['name']) == norm(name) and (scope is None or all(x.get(k) == v for k, v in scope.items()))]
    if len(found) > 1:
        raise ValueError(f'Coincidencia ambigua: {name}')
    return found[0] if found else None


def synchronize(manifest, snapshot, api=None, journal=None):
    """Reutiliza IDs y deja en paz campos no incluidos en el manifiesto."""
    data = json.loads(json.dumps(snapshot))
    operations = []
    mappings = {}
    order = ['categories', 'campuses', 'buildings', 'structures', 'rooms']
    for kind in order:
        for index, item in enumerate(manifest[kind]):
            payload = {k: v for k, v in item.items() if k not in {'key', 'campusKey', 'categoryKey', 'buildingKey'}}
            scope = {}
            if 'campusKey' in item:
                payload['campusId'] = mappings[item['campusKey']]
                scope['campusId'] = payload['campusId']
            if 'buildingKey' in item:
                payload['buildingId'] = mappings[item['buildingKey']]
                scope['buildingId'] = payload['buildingId']
            if 'categoryKey' in item:
                payload['categoryId'] = mappings[item['categoryKey']]
            existing = unique(data[kind], item['name'], scope)
            # Las referencias de edificios, salas y grafos conservan sus IDs.
            if existing:
                if kind == 'rooms' and existing['floor'] != payload['floor']:
                    raise ValueError(f'Conflicto de piso: {item["name"]}; revisar referencias antes de aplicar.')
                for key in ('photoUrl', 'categoryId', 'openTime', 'closeTime'):
                    if key in existing and key not in payload:
                        payload[key] = existing[key]
                # Conservar ajustes de cámara ya elegidos por el usuario.
                if kind == 'campuses':
                    payload.update({key: existing.get(key, 0) for key in ['zoom', 'pitch', 'bearing']})
                changes = {k: v for k, v in payload.items() if existing.get(k) != v}
                identifier = existing['id']
                action = 'update' if changes else 'unchanged'
            else:
                changes = payload.copy()
                identifier = f'pending:{item.get("key", kind+str(index))}'
                action = 'create'
            op = dict(kind=kind, action=action, name=item['name'], id=identifier, changes=changes)
            if api and action != 'unchanged':
                path = '/api/campus/' + kind
                if existing:
                    api.request('PUT', path + '/' + identifier, payload)
                    existing.update(payload)
                else:
                    api.request('POST', path, payload)
                    records = api.request('GET', path)
                    created = unique(records, item['name'], scope)
                    if not created:
                        raise RuntimeError('No se pudo verificar el registro creado: ' + item['name'])
                    identifier = created['id']
                    data[kind] = records
                op['id'] = identifier
            elif not existing:
                data[kind].append(dict(payload, id=identifier))
            operations.append(op)
            if journal:
                journal(operations)
            if 'key' in item:
                mappings[item['key']] = identifier
    return operations, mappings


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    path.chmod(0o600)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--extract', action='store_true')
    parser.add_argument('--ref', default='origin/main')
    parser.add_argument('--base-url', default='http://localhost:5000')
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    if args.extract:
        save(MANIFEST, extract(args.ref))
        print('Manifiesto de TI2 extraído y verificado.')
        return
    manifest = json.loads(MANIFEST.read_text())
    api = Api(args.base_url)
    snapshot = api.snapshot()
    report = MOBILE / '.dart_tool/campus-sync' / dt.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    report.mkdir(parents=True, exist_ok=True)
    save(report / 'before.json', snapshot)
    operations, _ = synchronize(manifest, snapshot)
    save(report / 'preview.json', operations)
    summary = {kind: {a: sum(o['kind'] == kind and o['action'] == a for o in operations) for a in ['create', 'update', 'unchanged']} for kind in snapshot}
    print(json.dumps(summary, ensure_ascii=False))
    print('Respaldo y vista previa:', report.relative_to(MOBILE))
    if not args.apply:
        return
    token = os.environ.get('UCT_CAMPUS_ADMIN_TOKEN')
    if not token:
        email = os.environ.get('UCT_CAMPUS_ADMIN_EMAIL') or input('Correo Administrador: ')
        password = os.environ.get('UCT_CAMPUS_ADMIN_PASSWORD') or getpass.getpass('Contraseña: ')
        token = api.request('POST', '/api/identity/login', dict(email=email, password=password))['token']
    api.token = token
    # JWT se verifica en el servidor; no se modifica Identity ni se crean usuarios.
    try:
        applied, _ = synchronize(manifest, snapshot, api, lambda ops: save(report / 'operations.json', ops))
    finally:
        save(report / 'after.json', api.snapshot())
    save(report / 'operations.json', applied)
    print('Sincronización completada. Ejecuta otra comparación para verificar idempotencia.')


if __name__ == '__main__':
    main()
