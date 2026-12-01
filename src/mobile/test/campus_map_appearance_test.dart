import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/presentation/screens/map/campuses/campus_map_appearance.dart';

void main() {
  const jp = Campus(
    id: '855f802e-311d-418e-b1a3-80cc2c360625',
    name: 'San Juan Pablo II',
    address: '',
    latitude: -38.702,
    longitude: -72.547,
  );
  const sf = Campus(
    id: 'campus-san-francisco',
    name: 'Campus San Francisco',
    address: '',
    latitude: -38.737842,
    longitude: -72.601784,
  );

  test('restaura todas las propiedades al salir de Juan Pablo II', () async {
    final nativeState = <String, Object>{};
    Future<void> apply(Campus? campus) => applyMapAppearance(
      properties: mapAppearanceFor(campus),
      setProperty: (key, value) async => nativeState[key] = value,
      isCurrent: () => true,
      onUnsupported: (_, _) => fail('No se esperaba un error'),
    );
    await apply(null);
    final previous = Map<String, Object>.of(nativeState);
    await apply(jp);
    expect(nativeState, isNot(equals(previous)));
    expect(nativeState['colorRoads'], '#D5D8D4');
    expect(nativeState['colorGreenspace'], '#75AE55');
    await apply(null);
    expect(nativeState, previous);
  });

  test('San Francisco recibe tonos verdes y pavimento cemento', () {
    final appearance = mapAppearanceFor(sf);
    expect(appearance['colorGreenspace'], '#75AE55');
    expect(appearance['colorRoads'], '#D5D8D4');
    expect(appearance['colorBuildings'], '#FCFCFA');
  });

  test('una propiedad no soportada no impide las siguientes', () async {
    final applied = <String>[];
    final unsupported = <String>[];
    await applyMapAppearance(
      properties: {
        'theme': 'default',
        'show3dTrees': true,
        'colorWater': '#8BC9D9',
      },
      setProperty: (key, value) async {
        if (key == 'show3dTrees') throw UnsupportedError('SDK anterior');
        applied.add(key);
      },
      isCurrent: () => true,
      onUnsupported: (key, _) => unsupported.add(key),
    );
    expect(applied, ['theme', 'colorWater']);
    expect(unsupported, ['show3dTrees']);
  });

  test(
    'detiene propiedades pendientes si cambia el campus o el estilo',
    () async {
      final first = Completer<void>();
      final pending = Completer<void>();
      final applied = <String>[];
      var current = true;
      final work = applyMapAppearance(
        properties: {'colorLand': '#F0EEDC', 'colorWater': '#8BC9D9'},
        setProperty: (key, _) async {
          applied.add(key);
          first.complete();
          await pending.future;
        },
        isCurrent: () => current,
        onUnsupported: (_, _) => fail('No se esperaba un error'),
      );
      await first.future;
      current = false;
      pending.complete();
      await work;
      expect(applied, ['colorLand']);
    },
  );
}
