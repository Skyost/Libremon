import 'dart:math';

/// An editable layer anchored at the top left of an integer canvas.
abstract class Decoration<I> {
  /// Create a movable layer at a given location.
  Decoration(this.id, this.x, this.y, {this.behind = false});

  /// Content key.
  final I id;

  /// Horizontal anchor.
  int x;

  /// Vertical anchor.
  int y;

  /// Draw behind the subject when true.
  bool behind;

  /// Width of the artwork.
  int get w;

  /// Height of the artwork.
  int get h;

  /// Width of the editing area.
  int get canvasWidth;

  /// Height of the editing area.
  int get canvasHeight;

  /// Whether all edges lie inside the canvas.
  bool get fits => x >= 0 && y >= 0 && w > 0 && h > 0 && x + w <= canvasWidth && y + h <= canvasHeight;

  /// Hit test with exclusive right and bottom edges.
  bool contains(int u, int v) => u >= x && u < x + w && v >= y && v < y + h;

  /// Move within the canvas.
  void shift(int u, int v) {
    x = u.clamp(0, canvasWidth - w);
    y = v.clamp(0, canvasHeight - h);
  }

  /// Compact record of identity, position and depth.
  List<Object?> toJson() => [id, x, y, behind];
}

/// Keep an integer point inside a circular editing area.
Point<int> boundToDisc(int x, int y, int radius) {
  if (radius <= 0) {
    throw ArgumentError.value(radius);
  }
  final num scale = max(1, sqrt(x * x + y * y) / radius);
  return Point<int>((x / scale).truncate(), (y / scale).truncate());
}

/// A frozen composition keeps the subjects independent of later party changes.
class PhotoComposition<P> {
  /// Positions available in the shot, in subject order.
  const PhotoComposition(this.offsets);

  /// Relative positions, measured in the caller's units.
  final List<P> offsets;

  /// Copy subjects that fit in the frame, in order.
  List<T> capture<T>(Iterable<T> subjects, T Function(T) snapshot) => subjects.take(offsets.length).map(snapshot).toList();

  /// Relative position for one subject.
  P position(int index) => offsets[index];
}

/// Ordered, bounded photo album.
class Gallery<T> extends Iterable<T> {
  @override
  Iterator<T> get iterator => _items.iterator;
  @override
  int get length => _items.length;

  /// Read a photo in capture order.
  T operator [](int index) => _items[index];

  /// Create an album with a fixed maximum size.
  Gallery(this.capacity) : assert(capacity > 0, 'Expected capacity > 0');

  /// Maximum number of photos.
  final int capacity;
  final List<T> _items = [];

  /// Read-only snapshot of the album.
  List<T> get items => List.unmodifiable(_items);

  /// Whether the next picture would overflow.
  bool get full => _items.length >= capacity;

  /// Store a photo, returning false if full.
  bool add(T item) {
    if (full) {
      return false;
    }
    _items.add(item);
    return true;
  }

  /// Replace the contents after checking capacity.
  void restore(Iterable<T> saved) {
    final List<T> entries = saved.take(capacity + 1).toList();
    if (entries.length > capacity) {
      throw const FormatException('Gallery full');
    }
    _items
      ..clear()
      ..addAll(entries);
  }

  /// Delete and return a photo.
  T removeAt(int index) => _items.removeAt(index);

  /// Move through the album with wraparound.
  int next(int index, int step) => _items.isEmpty ? 0 : (index + step) % _items.length;

  /// Remove every picture.
  void clear() => _items.clear();

  /// A serializable snapshot when each picture supports JSON.
  List<T> toJson() => items;
}
