import 'dart:math' as math;

bool pointInPolygon(List<double> p, List<List<double>> ring) {
  var inside = false;
  for (var i = 1; i < ring.length; i++) {
    final a = ring[i - 1], b = ring[i];
    final cross = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
    if (cross.abs() < 1e-12 &&
        p[0] >= math.min(a[0], b[0]) - 1e-12 &&
        p[0] <= math.max(a[0], b[0]) + 1e-12 &&
        p[1] >= math.min(a[1], b[1]) - 1e-12 &&
        p[1] <= math.max(a[1], b[1]) + 1e-12)
      return true;
    if ((a[1] > p[1]) != (b[1] > p[1]) &&
        p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0])
      inside = !inside;
  }
  return inside;
}

bool _crosses(List<double> a, List<double> b, List<double> c, List<double> d) {
  double side(List<double> p, List<double> q, List<double> r) =>
      (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]);
  return side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0;
}

bool segmentInsidePolygon(
  List<double> a,
  List<double> b,
  List<List<double>> ring,
) =>
    pointInPolygon(a, ring) &&
    pointInPolygon(b, ring) &&
    !List.generate(
      ring.length - 1,
      (i) => i,
    ).any((i) => _crosses(a, b, ring[i], ring[i + 1])) &&
    pointInPolygon([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], ring);
bool segmentCrossesPolygon(
  List<double> a,
  List<double> b,
  List<List<double>> ring,
) =>
    pointInPolygon(a, ring) ||
    pointInPolygon(b, ring) ||
    List.generate(
      ring.length - 1,
      (i) => i,
    ).any((i) => _crosses(a, b, ring[i], ring[i + 1]));
