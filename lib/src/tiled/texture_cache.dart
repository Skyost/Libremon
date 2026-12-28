import 'dart:collection';
import 'dart:ui';

import 'package:libremon/src/tiled/block_canvas.dart';
import 'package:libremon/src/tiled/tile_work.dart';

/// Retained pictures backing a movable texture window.
final class _Window {
  _Window(this.blocks, this.region);

  final TileBlocks blocks;
  Rect region;
  late final int bytes = _measure();

  int _measure() {
    var total = 0;
    for (var y = 0; y < blocks.rows; y++) {
      for (var x = 0; x < blocks.columns; x++) {
        total += blocks.picture(x, y)?.approximateBytesUsed ?? 0;
      }
    }
    return total;
  }
}

/// An LRU budget shared by the layers of each visible map. Images and
/// recordings transfer to the cache on publication and are released together.
final class TileTextureCache<K extends Object, L extends Object> {
  /// [extraBytes] and [onRelease] account for map-specific resources, such
  /// as lighting masks and furniture, that share the map's lifetime.
  TileTextureCache({required this.budget, this.extraBytes, this.onRelease}) : assert(budget >= 0, 'Texture budget cannot be negative');

  /// Soft byte limit. A wide viewport can pin more than the budget.
  final int budget;

  /// Additional storage associated with one map.
  final int Function(K)? extraBytes;

  /// Releases additional storage for an evicted map.
  final void Function(K)? onRelease;

  /// Keys protected from eviction for the current viewport.
  final pinned = <K>{};
  final _recent = <K>{};
  final _images = <L, Map<K, Image>>{};
  final _windows = <(K, L), _Window>{};

  /// Live read-only view, suitable for sampling and preload planning.
  Map<K, Image> layer(L id) => UnmodifiableMapView(_images.putIfAbsent(id, () => <K, Image>{}));

  /// Origin and size of the cropped texture, or null for a full image.
  Rect? region(K key, L id) => _windows[(key, id)]?.region;

  /// Total estimated memory, including retained pictures.
  int get bytes {
    var total = 0;
    for (final Map<K, Image> layer in _images.values) {
      for (final Image image in layer.values) {
        total += image.width * image.height * 4;
      }
    }
    for (final _Window window in _windows.values) {
      total += window.bytes;
    }
    for (final K key in _recent) {
      total += extraBytes?.call(key) ?? 0;
    }
    return total;
  }

  void _touch(K key) {
    _recent
      ..remove(key)
      ..add(key);
  }

  void _release(K key) {
    _recent.remove(key);
    for (final MapEntry<L, Map<K, Image>> entry in _images.entries) {
      entry.value.remove(key)?.dispose();
      _windows.remove((key, entry.key))?.blocks.dispose();
    }
    onRelease?.call(key);
  }

  /// Trims the working set, protecting [keep] even on a cache miss.
  void trim(K keep) => trimTextures(
    _recent,
    overBudget: () => bytes > budget,
    pinned: (key) => key == keep || pinned.contains(key),
    release: _release,
  );

  Image _replace(K key, L id, Image image) {
    final Map<K, Image> layer = _images.putIfAbsent(id, () => <K, Image>{});
    final Image? old = layer[key];
    if (!identical(old, image)) {
      old?.dispose();
    }
    layer[key] = image;
    _touch(key);
    trim(key);
    return image;
  }

  /// Publishes a complete image, releasing a previous recording if present.
  Image store(K key, L id, Image image) {
    _windows.remove((key, id))?.blocks.dispose();
    return _replace(key, id, image);
  }

  /// Publishes the first window of a finished recording.
  Image publish(K key, L id, TileBlocks blocks, Rect region) {
    final Image image = blocks.rasterize(region);
    _windows.remove((key, id))?.blocks.dispose();
    if (region == (Offset.zero & blocks.size)) {
      blocks.dispose();
    } else {
      _windows[(key, id)] = _Window(blocks, region);
    }
    return _replace(key, id, image);
  }

  /// Accesses a resident texture. A null [view] promotes a window to the
  /// full map. Only a change in window bounds triggers rasterisation.
  Image? get(K key, L id, Rect? view, {void Function(Duration)? onSlide}) {
    final Image? image = _images[id]?[key];
    if (image == null) {
      return null;
    }
    _touch(key);
    final _Window? window = _windows[(key, id)];
    if (window == null) {
      return image;
    }
    final TileBlocks blocks = window.blocks;
    final Rect full = Offset.zero & blocks.size;
    final Rect crop = view == null ? full : tileWindow(blocks.size, view, current: window.region, block: blocks.block.toDouble());
    final Rect next = crop.isEmpty ? full : crop;
    if (next == window.region) {
      return image;
    }
    final Stopwatch? timer = view != null && onSlide != null ? (Stopwatch()..start()) : null;
    final Image moved = blocks.rasterize(next, previous: (image, window.region));
    if (next == full) {
      _windows.remove((key, id));
      blocks.dispose();
    } else {
      window.region = next;
    }
    _replace(key, id, moved);
    if (timer != null) {
      onSlide!(timer.elapsed);
    }
    return moved;
  }

  /// Releases all layers and unpins maps. Existing layer views remain valid.
  void clear() {
    _recent.toList().forEach(_release);
    pinned.clear();
  }
}
