import 'dart:ui';

/// Prioritise seams in camera space. All distances are in map pixels.
class TilePreloadPlan<K> {
  /// [heading] is the desired look-ahead displacement from the view centre.
  ///
  /// [neighbours] are maps joined by a seam, with their bounds in the
  /// coordinates of [current]. [warps] are maps reached through a door or
  /// warp: the cell to step on, in [current], and the part of the
  /// destination to prepare, in its own coordinates. List every way out, not
  /// only the maps drawn across the edges, or a crossing must bake the next
  /// map during a frame.
  TilePreloadPlan(this.current, Iterable<(K, Rect)> neighbours, {required Rect view, required double margin, Offset heading = Offset.zero, Iterable<(K, Rect, Rect)> warps = const []}) {
    if (margin < 0 || !margin.isFinite) {
      throw ArgumentError.value(margin);
    }
    final Rect nearby = view.inflate(margin);
    final Offset ahead = view.center + heading;
    final Set<K> shown = {current};
    final candidates = <K, (double, Rect)>{};
    for (final (K key, Rect bounds) in neighbours) {
      if (view.overlaps(bounds)) {
        shown.add(key);
        candidates.remove(key);
      } else if (!shown.contains(key) && nearby.overlaps(bounds)) {
        final double x = ahead.dx - ahead.dx.clamp(bounds.left, bounds.right);
        final double y = ahead.dy - ahead.dy.clamp(bounds.top, bounds.bottom);
        final double d = x * x + y * y;
        if (d < (candidates[key]?.$1 ?? double.infinity)) {
          candidates[key] = (d, nearby.shift(-bounds.topLeft));
        }
      }
    }
    for (final (K key, Rect at, Rect arrival) in warps) {
      if (shown.contains(key) || !nearby.overlaps(at)) {
        continue;
      }
      final double x = ahead.dx - ahead.dx.clamp(at.left, at.right);
      final double y = ahead.dy - ahead.dy.clamp(at.top, at.bottom);
      final double d = x * x + y * y;
      if (d < (candidates[key]?.$1 ?? double.infinity)) {
        candidates[key] = (d, arrival);
      }
    }
    visible = Set.unmodifiable(shown);
    final List<K> order = candidates.keys.toList()..sort((a, b) => candidates[a]!.$1.compareTo(candidates[b]!.$1));
    neighboursInOrder = List.unmodifiable([for (final K k in order) (k, candidates[k]!.$2)]);
  }

  /// Active map.
  final K current;

  /// Maps to pin, even if they exceed the available budget.
  late final Set<K> visible;

  /// Off-screen candidates and their preload rectangles in local coordinates.
  late final List<(K, Rect)> neighboursInOrder;

  /// The look-ahead, in map pixels, to finish baking a map before reaching
  /// it at [speed] map pixels per second, when baking takes [bake] at the
  /// frame budget. Use it as the margin, with the heading in the direction
  /// of travel: running needs about twice the walking margin.
  static double leadFor(double speed, {Duration bake = const Duration(milliseconds: 600)}) => speed * bake.inMicroseconds / Duration.microsecondsPerSecond;

  /// Account for all pinned maps before reserving whole layer sets.
  Iterable<(K, Rect)> reserve(int maxBytes, int Function(K) bytes) sync* {
    int available = maxBytes;
    for (final K key in visible) {
      available -= bytes(key);
    }
    for (final (K key, Rect window) in neighboursInOrder) {
      final int cost = bytes(key);
      if (cost > available) {
        continue;
      }
      available -= cost;
      yield (key, window);
    }
  }

  /// Recheck each layer lazily so other work can satisfy it between frames.
  static Iterable<L> missing<L>(Iterable<L> layers, bool Function(L) ready) => layers.where((layer) => !ready(layer));
}
