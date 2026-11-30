import 'dart:math' as math;

/// Filtra variaciones de GPS antes de solicitar un nuevo cálculo.
class RouteDeviationMonitor {
  int _consecutive = 0;
  DateTime? _lastAttempt;

  bool sample({
    required double distanceMeters,
    required double accuracyMeters,
    required DateTime now,
  }) {
    if (!distanceMeters.isFinite ||
        !accuracyMeters.isFinite ||
        accuracyMeters < 0 ||
        accuracyMeters > 20) {
      _consecutive = 0;
      return false;
    }
    _consecutive = distanceMeters > math.max(25.0, accuracyMeters * 2)
        ? _consecutive + 1
        : 0;
    if (_consecutive < 3 ||
        (_lastAttempt != null &&
            now.difference(_lastAttempt!) < const Duration(seconds: 30)))
      return false;
    _consecutive = 0;
    _lastAttempt = now;
    return true;
  }

  void reset() {
    _consecutive = 0;
    _lastAttempt = null;
  }
}
