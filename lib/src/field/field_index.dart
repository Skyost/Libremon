import 'dart:ui';

/// Spatial index for static sprite anchors. Query in map coordinates, with
/// enough margin to include crowns, shadows and other off-centre artwork.
/// Rebuild when the layout changes. Results retain their original draw order.
class FieldIndex<T> {
  /// Partitions [items] by [anchor], with [bucketSize] in map pixels.
  FieldIndex(Iterable<T> items, Offset Function(T) anchor, {this.bucketSize = 256}) {
    if (!bucketSize.isFinite || bucketSize <= 0) {
      throw ArgumentError.value(bucketSize, 'bucketSize');
    }
    for (final (index, item) in items.indexed) {
      final Offset p = anchor(item);
      (_buckets[(_bucket(p.dx), _bucket(p.dy))] ??= []).add((index, p, item));
    }
  }

  /// Width and height of a bucket in map pixels.
  final double bucketSize;
  final _buckets = <(int, int), List<(int, Offset, T)>>{};
  List<(int, Offset, T)> _nearby = [];
  (int, int, int, int)? _previous;

  int _bucket(double value) => (value / bucketSize).floor();

  /// Anchors in [view], left and top inclusive, right and bottom exclusive.
  /// Only rebuilds the ordered candidates when a bucket boundary is crossed.
  Iterable<T> visible(Rect view) {
    if (view.isEmpty || !view.isFinite || _buckets.isEmpty) {
      return <T>[];
    }
    final int left = _bucket(view.left);
    final int top = _bucket(view.top);
    final int right = _bucket(view.right);
    final int bottom = _bucket(view.bottom);
    final bounds = (left, top, right, bottom);
    if (_previous != bounds) {
      _previous = bounds;
      _nearby = [];
      if ((right - left + 1) * (bottom - top + 1) > _buckets.length) {
        for (final MapEntry<(int, int), List<(int, Offset, T)>> entry in _buckets.entries) {
          final (int x, int y) = entry.key;
          if (left <= x && x <= right && top <= y && y <= bottom) {
            _nearby.addAll(entry.value);
          }
        }
      } else {
        for (var y = top; y <= bottom; y++) {
          for (var x = left; x <= right; x++) {
            final List<(int, Offset, T)>? items = _buckets[(x, y)];
            if (items != null) {
              _nearby.addAll(items);
            }
          }
        }
      }
      _nearby.sort((a, b) => a.$1.compareTo(b.$1));
    }
    return _nearby.where((entry) => view.contains(entry.$2)).map((entry) => entry.$3);
  }
}
