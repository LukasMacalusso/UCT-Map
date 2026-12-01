import 'package:geolocator/geolocator.dart';

/// Reutiliza lecturas GPS fiables y agrupa solicitudes concurrentes.
class RecentPosition {
  RecentPosition({DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  Position? _last;
  Future<Position>? _pending;
  int _generation = 0;
  void clear() {
    _last = null;
    _generation++;
  }

  void record(Position position) {
    if (position.latitude.isFinite &&
        position.longitude.isFinite &&
        position.latitude.abs() <= 90 &&
        position.longitude.abs() <= 180 &&
        position.accuracy.isFinite &&
        position.accuracy >= 0 &&
        position.accuracy <= 20 &&
        !position.timestamp.isAfter(_now().add(const Duration(seconds: 2)))) {
      if (_last == null || !position.timestamp.isBefore(_last!.timestamp))
        _last = position;
    }
  }

  Position? cached({Duration maximumAge = const Duration(seconds: 15)}) {
    final p = _last;
    if (p == null) return null;
    final age = _now().difference(p.timestamp);
    return age >= const Duration(seconds: -2) && age <= maximumAge ? p : null;
  }

  Future<Position> get(Future<Position> Function() load) async {
    final fresh = cached();
    if (fresh != null) return fresh;
    if (_pending != null) return _pending!;
    final generation = _generation;
    final request = load().timeout(const Duration(seconds: 8));
    _pending = request;
    try {
      final position = await request;
      final age = _now().difference(position.timestamp);
      if (age > const Duration(seconds: 15) ||
          age < const Duration(seconds: -2))
        throw StateError('La lectura GPS no es reciente');
      if (generation == _generation) record(position);
      return position;
    } finally {
      if (identical(request, _pending)) _pending = null;
    }
  }
}
