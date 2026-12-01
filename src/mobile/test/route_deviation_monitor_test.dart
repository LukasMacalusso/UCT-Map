import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/navigation/route_deviation_monitor.dart';

void main() {
  test('requiere tres muestras, ignora saltos aislados y respeta espera', () {
    final monitor = RouteDeviationMonitor();
    final start = DateTime(2026, 1, 1);
    bool sample(double distance, int seconds, {double accuracy = 5}) =>
        monitor.sample(
          distanceMeters: distance,
          accuracyMeters: accuracy,
          now: start.add(Duration(seconds: seconds)),
        );
    expect(sample(40, 0), isFalse);
    expect(sample(2, 1), isFalse);
    expect(sample(40, 2), isFalse);
    expect(sample(40, 3), isFalse);
    expect(sample(40, 4), isTrue);
    expect(sample(40, 5), isFalse);
    expect(sample(40, 6), isFalse);
    expect(sample(40, 7), isFalse);
    expect(sample(40, 35), isTrue);
    expect(sample(40, 70, accuracy: 100), isFalse);
  });
}
