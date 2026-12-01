/// Motor puro: arcos dirigidos, Dijkstra ponderado y Yen para caminos simples.
/// Los extremos virtuales solo viven en memoria y no tienen coordenadas.
class RouteArc {
  const RouteArc(this.id, this.from, this.to, this.seconds, this.edgeIndex);
  final int id, edgeIndex;
  final Object from, to;
  final double seconds;
}

class WeightedPath {
  WeightedPath(this.nodes, this.arcs)
    : seconds = arcs.fold(0.0, (s, e) => s + e.seconds);
  final List<Object> nodes;
  final List<RouteArc> arcs;
  final double seconds;
  String get key => arcs.map((a) => a.id).join(',');
}

class YenResult {
  const YenResult(this.paths, this.truncated);
  final List<WeightedPath> paths;
  final bool truncated;
}

class _Heap<T> {
  _Heap(this.compare);
  final int Function(T, T) compare;
  final _items = <T>[];
  bool get isNotEmpty => _items.isNotEmpty;
  void add(T v) {
    _items.add(v);
    var i = _items.length - 1;
    while (i > 0) {
      final p = (i - 1) ~/ 2;
      if (compare(_items[p], _items[i]) <= 0) break;
      final old = _items[p];
      _items[p] = _items[i];
      _items[i] = old;
      i = p;
    }
  }

  T pop() {
    final first = _items.first, last = _items.removeLast();
    if (_items.isEmpty) return first;
    _items[0] = last;
    var i = 0;
    while (true) {
      final l = i * 2 + 1, r = l + 1;
      if (l >= _items.length) break;
      final c = r < _items.length && compare(_items[r], _items[l]) < 0 ? r : l;
      if (compare(_items[i], _items[c]) <= 0) break;
      final old = _items[i];
      _items[i] = _items[c];
      _items[c] = old;
      i = c;
    }
    return first;
  }
}

YenResult yenPaths(
  List<RouteArc> arcs,
  Object start,
  Object end, {
  required int limit,
  required int maxExpansions,
  required bool Function(WeightedPath, List<WeightedPath>) distinct,
}) {
  if (limit < 1 ||
      limit > 3 ||
      maxExpansions < 1 ||
      arcs.map((a) => a.id).toSet().length != arcs.length ||
      arcs.any((a) => !a.seconds.isFinite || a.seconds < 0))
    throw ArgumentError('Grafo ponderado u opciones inválidas');
  final adjacency = <Object, List<RouteArc>>{};
  for (final a in arcs) {
    adjacency.putIfAbsent(a.from, () => []).add(a);
  }
  var expansions = 0;
  var truncated = false;
  var sequence = 0;
  WeightedPath? shortest(
    Object origin,
    Set<Object> blockedNodes,
    Set<int> blockedArcs,
  ) {
    final distances = <Object, double>{origin: 0},
        previous = <Object, RouteArc>{};
    final visited = <Object>{};
    final queue = _Heap<({Object node, double cost, int order})>((a, b) {
      final cost = a.cost.compareTo(b.cost);
      return cost != 0 ? cost : a.order.compareTo(b.order);
    })..add((node: origin, cost: 0, order: sequence++));
    while (queue.isNotEmpty) {
      if (expansions >= maxExpansions) {
        truncated = true;
        return null;
      }
      final current = queue.pop();
      if (!visited.add(current.node)) continue;
      expansions++;
      if (current.node == end) {
        final reversed = <RouteArc>[];
        var node = end;
        while (node != origin) {
          final arc = previous[node];
          if (arc == null) return null;
          reversed.add(arc);
          node = arc.from;
        }
        final path = reversed.reversed.toList();
        return WeightedPath([origin, ...path.map((a) => a.to)], path);
      }
      for (final arc in adjacency[current.node] ?? <RouteArc>[]) {
        if (blockedNodes.contains(arc.to) ||
            blockedArcs.contains(arc.id) ||
            visited.contains(arc.to))
          continue;
        final cost = current.cost + arc.seconds;
        if (cost < (distances[arc.to] ?? double.infinity)) {
          distances[arc.to] = cost;
          previous[arc.to] = arc;
          queue.add((node: arc.to, cost: cost, order: sequence++));
        }
      }
    }
    return null;
  }

  final first = shortest(start, {}, {});
  if (first == null) return YenResult([], truncated);
  final accepted = <WeightedPath>[first], selected = <WeightedPath>[first];
  final seen = <String>{first.key};
  final candidates = _Heap<WeightedPath>((a, b) {
    final cost = a.seconds.compareTo(b.seconds);
    return cost != 0 ? cost : a.key.compareTo(b.key);
  });
  // Se consideran también caminos filtrados para que sus desvíos puedan dar
  // alternativas distintas. El presupuesto acota todas las búsquedas Dijkstra.
  while (selected.length < limit && !truncated) {
    final last = accepted.last;
    for (var i = 0; i < last.arcs.length; i++) {
      final root = last.arcs.take(i).toList();
      final removed = <int>{};
      for (final p in accepted) {
        if (p.arcs.length <= i) continue;
        var same = true;
        for (var j = 0; j < i; j++) {
          if (p.arcs[j].id != root[j].id) {
            same = false;
            break;
          }
        }
        if (same) removed.add(p.arcs[i].id);
      }
      final spur = shortest(last.nodes[i], last.nodes.take(i).toSet(), removed);
      if (spur != null) {
        final path = WeightedPath(
          [...last.nodes.take(i), ...spur.nodes],
          [...root, ...spur.arcs],
        );
        if (path.nodes.toSet().length == path.nodes.length &&
            seen.add(path.key))
          candidates.add(path);
      }
      if (truncated) break;
    }
    if (candidates.isNotEmpty) {
      final next = candidates.pop();
      accepted.add(next);
      if (distinct(next, selected)) selected.add(next);
    } else {
      break;
    }
  }
  return YenResult(List.unmodifiable(selected), truncated);
}
