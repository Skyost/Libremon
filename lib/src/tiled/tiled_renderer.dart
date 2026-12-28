import 'dart:math';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:libremon/src/tiled/preload_plan.dart';
import 'package:libremon/src/tiled/tile_work.dart';
import 'package:libremon/src/tiled/tiled_field.dart';
import 'package:tiled/tiled.dart';

/// Composes the tile layers of a [TiledField] into two images: the ground
/// below the characters and the layers marked `above` over them.
///
/// Composing once and drawing two images per frame is much cheaper than
/// drawing every tile, and keeps neighbouring tiles exactly aligned during
/// camera motion and fractional zoom. Animated tiles are drawn from their
/// first frame.
class TiledRenderer {
  /// A renderer for [field] with its tileset [images].
  TiledRenderer(this.field, this.images);

  /// The map drawn.
  final TiledField field;

  /// Tileset images by source path, as written in the map.
  final Map<String, Image> images;

  /// Loads every tileset image of [field] with [load], for example
  /// `(path) => game.images.load('maps/$path')`.
  static Future<TiledRenderer> load(
    TiledField field,
    Future<Image> Function(String source) load,
  ) async {
    final Set<String> sources = {for (final image in field.tiled.tiledImages()) ?image.source};
    final loaded = Map<String, Image>.fromIterables(sources, await Future.wait(sources.map(load)));
    return TiledRenderer(field, loaded);
  }

  Image? _below;
  Image? _aboveImage;
  TiledBake? _bake;
  bool _disposed = false;

  /// Whether this map declares a visible foreground layer.
  late final bool hasAbove = field.tileLayers.any((layer) => layer.visible && layer.name != field.collisionLayer && _above(layer));

  /// Whether every required layer is composed.
  bool get ready => _below != null && (!hasAbove || _aboveImage != null);

  /// The layers drawn under the characters. Finishes an unfinished
  /// [bake] of them at once, so a fast crossing never shows a blank map.
  Image get below => _below ??= _finish(false);

  /// The layers marked `above`, drawn over the characters. Check [hasAbove]
  /// first to avoid explicitly requesting a full-size transparent image.
  Image get above => _aboveImage ??= _finish(true);

  Image _finish(bool above) {
    final TiledBake work = _bake != null && _bake!.above == above ? _bake! : bake(above: above);
    work.advance();
    return work.publish();
  }

  /// Starts composing one layer over several frames: call
  /// [TiledBake.advance] with a time budget until it returns true, then
  /// [TiledBake.publish]. Nothing is published before the last tile, and
  /// starting another bake cancels this one.
  TiledBake bake({required bool above}) {
    if (_disposed) {
      throw StateError('The map renderer has been disposed');
    }
    final TiledBake? pending = _bake;
    if (pending != null && pending.above == above) {
      return pending;
    }
    pending?.cancel();
    return _bake = TiledBake._(this, above);
  }

  /// Composes the missing layers within [budget] per frame. Returns false
  /// when [cancelled] becomes true or the renderer is disposed first, in
  /// which case nothing unfinished is published.
  Future<bool> warm({Duration budget = TileRecording.frameBudget, bool Function()? cancelled}) async {
    for (final bool above in TilePreloadPlan.missing<bool>([false, if (hasAbove) true], (layer) => (layer ? _aboveImage : _below) != null)) {
      final TiledBake work = bake(above: above);
      bool stale() => _disposed || !identical(_bake, work) || (cancelled?.call() ?? false);
      if (!await work.run(budget: budget, cancelled: stale)) {
        if (identical(_bake, work)) {
          work.cancel();
        }
        return false;
      }
      work.publish();
    }
    return true;
  }

  static bool _above(TileLayer layer) => layer.properties.getValue<bool>('above') ?? false;

  /// Unscaled cell size for follower paths and grass interactions.
  late final Size cellSize = Size(field.metrics.width.toDouble(), field.metrics.height.toDouble());

  /// Size of the map in pixels.
  Size get size => Size(field.width * cellSize.width, field.height * cellSize.height);

  /// Estimated bytes for full-resolution RGBA layers, excluding the
  /// source atlases shared between maps. Does not allocate the textures.
  int get textureBytes => field.width * field.height * field.metrics.width * field.metrics.height * (hasAbove || _aboveImage != null ? 8 : 4);

  final _sources = <int, (Image, Rect)?>{};
  (Image, Rect)? _source(int gid) {
    final Tileset tileset = field.tiled.tilesetByTileGId(gid);
    final int local = gid - (tileset.firstGid ?? 0);
    final Tile tile = tileset.tiles.where((e) => e.localId == local).firstOrNull ?? Tile(localId: local);
    final String? source = (tile.image ?? tileset.image)?.source;
    final Image? image = images[source];
    if (image == null) {
      return null;
    }
    final Rectangle<num> r = tileset.computeDrawRect(tile);
    return (image, Rect.fromLTWH(r.left.toDouble(), r.top.toDouble(), r.width.toDouble(), r.height.toDouble()));
  }

  Iterable<void> _record(Canvas canvas, bool Function(TileLayer) include) sync* {
    final pen = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    var visited = 0;
    for (final TileLayer layer in field.tileLayers) {
      if (!layer.visible || !include(layer) || layer.name == field.collisionLayer) {
        continue;
      }
      pen.color = Color.fromRGBO(0, 0, 0, layer.opacity);
      final List<List<Gid>> rows = layer.tileData ?? const <List<Gid>>[];
      for (final (y, row) in rows.indexed) {
        for (final (x, gid) in row.indexed) {
          final (Image, Rect)? source = gid.tile == 0 ? null : _sources.putIfAbsent(gid.tile, () => _source(gid.tile));
          if (source != null) {
            final (Image image, Rect src) = source;
            // Taller tiles rise from the bottom of their cell.
            final dst = Rect.fromLTWH(x * cellSize.width, (y + 1) * cellSize.height - src.height, src.width, src.height);
            _drawFlipped(canvas, image, src, dst, gid.flips, pen);
          }
          if (++visited % TiledBake.stride == 0) {
            yield null;
          }
        }
      }
    }
  }

  static void _drawFlipped(Canvas canvas, Image image, Rect src, Rect dst, Flips flips, Paint pen) {
    if (!flips.horizontally && !flips.vertically && !flips.diagonally) {
      canvas.drawImageRect(image, src, dst, pen);
      return;
    }
    canvas.save();
    canvas.translate(dst.center.dx, dst.center.dy);
    if (flips.diagonally) {
      // A diagonal flip swaps the axes: a quarter turn and a mirror.
      canvas.scale(dst.width / dst.height, dst.height / dst.width);
      canvas.rotate(pi / 2);
      canvas.scale(1, -1);
    }
    canvas.scale(flips.horizontally ? -1 : 1, flips.vertically ? -1 : 1);
    canvas.drawImageRect(
      image,
      src,
      Rect.fromCenter(center: Offset.zero, width: dst.width, height: dst.height),
      pen,
    );
    canvas.restore();
  }

  /// Releases the composed images.
  void dispose() {
    _disposed = true;
    _bake?.cancel();
    _bake = null;
    _sources.clear();
    _below?.dispose();
    _aboveImage?.dispose();
    _below = null;
    _aboveImage = null;
  }
}

/// One layer of a [TiledRenderer] being composed over several frames.
class TiledBake {
  TiledBake._(this.renderer, this.above) : _recording = TileRecording((canvas) => renderer._record(canvas, above ? TiledRenderer._above : (layer) => !TiledRenderer._above(layer)));

  /// How many cells are visited between two budget checks.
  static const stride = 64;

  /// The renderer composed.
  final TiledRenderer renderer;

  /// Whether this is the layer over the characters.
  final bool above;

  final TileRecording _recording;

  /// Whether every tile has been recorded.
  bool get done => _recording.done;

  /// Records tiles until [budget] has elapsed, or all of them without one.
  bool advance({Duration? budget}) => _recording.advance(budget: budget);

  /// Records within [budget] per frame until done. Returns false if
  /// [cancelled] became true between two frames; call [publish] after true.
  Future<bool> run({Duration budget = TileRecording.frameBudget, bool Function()? cancelled}) => _recording.run(budget: budget, cancelled: cancelled);

  /// Rasterises the finished recording and stores it in [renderer].
  Image publish() {
    final Picture picture = _recording.finish();
    renderer._bake = null;
    final Size size = renderer.size;
    final Image image = picture.toImageSync(max(1, size.width.ceil()), max(1, size.height.ceil()));
    picture.dispose();
    if (above) {
      renderer._aboveImage?.dispose();
      renderer._aboveImage = image;
    } else {
      renderer._below?.dispose();
      renderer._below = image;
    }
    return image;
  }

  /// Drops the unfinished recording.
  void cancel() {
    _recording.cancel();
    if (identical(renderer._bake, this)) {
      renderer._bake = null;
    }
  }
}

/// Keeps the renderers of the most recently visited maps, disposing the
/// oldest beyond [capacity].
class TiledCache<K> {
  /// A cache keeping the last [capacity] maps.
  TiledCache({this.capacity = 4, this.maxBytes}) {
    if (maxBytes != null && maxBytes! < 0) {
      throw RangeError.value(maxBytes!, 'maxBytes');
    }
    if (capacity < 0) {
      throw RangeError.value(capacity, 'capacity');
    }
  }

  /// How many maps it keeps.
  final int capacity;

  /// Optional soft budget for composed layers. A single foreground map
  /// may exceed it, but a preload never displaces the active map.
  final int? maxBytes;

  /// Estimated layer bytes of all retained maps, including lazy layers.
  int get textureBytes => _entries.values.fold(0, (total, renderer) => total + renderer.textureBytes);

  final _entries = <K, TiledRenderer>{};
  final _pinned = <K>{};

  int _generation = 0;

  /// Keeps [keys], such as every map in view, out of eviction until the
  /// next call, even beyond [capacity] or [maxBytes].
  void pin(Iterable<K> keys) {
    _pinned
      ..clear()
      ..addAll(keys);
  }

  /// The maps currently kept out of eviction.
  Set<K> get pinned => Set.unmodifiable(_pinned);

  void _evict(bool Function() over, Set<K> keep) => trimTextures(
    _entries.keys,
    overBudget: over,
    pinned: (key) => keep.contains(key) || _pinned.contains(key),
    release: (key) => _entries.remove(key)!.dispose(),
  );

  /// Pin the current view and warm the closest off-screen seams in travel order.
  Future<void> preloadView(TilePreloadPlan<K> plan, Future<TiledRenderer> Function(K key) load, {Duration budget = TileRecording.frameBudget}) {
    pin(plan.visible);
    return preload(plan.current, plan.neighboursInOrder.map((e) => e.$1), load, budget: budget);
  }

  /// Warms the nearest neighbours in priority order, composing within
  /// [budget] per frame. Call when entering [current], after caching it.
  /// [load] supplies a new renderer whose tileset images remain owned by
  /// the game. Space for the pinned maps and the whole candidate list is
  /// reserved in priority order, so two large neighbours never evict each
  /// other in a loop. A new request or [clear] cancels obsolete work
  /// without evicting the current map.
  Future<void> preload(
    K current,
    Iterable<K> neighbours,
    Future<TiledRenderer> Function(K key) load, {
    Duration budget = TileRecording.frameBudget,
  }) async {
    final int generation = ++_generation;
    if (capacity <= 1 || !_entries.containsKey(current)) {
      return;
    }
    final wanted = <K>{current};
    int reserved = _entries[current]!.textureBytes;
    for (final K key in _pinned) {
      if (key != current && _entries[key] != null) {
        wanted.add(key);
        reserved += _entries[key]!.textureBytes;
      }
    }
    for (final K key in neighbours) {
      if (wanted.length >= capacity || maxBytes != null && reserved >= maxBytes!) {
        break;
      }
      if (wanted.contains(key)) {
        continue;
      }
      final TiledRenderer? cached = _entries[key];
      if (cached != null) {
        if (maxBytes == null || reserved + cached.textureBytes <= maxBytes!) {
          reserved += cached.textureBytes;
          wanted.add(key);
          if (!cached.ready && !await cached.warm(budget: budget, cancelled: () => generation != _generation)) {
            return;
          }
        }
        continue;
      }
      bool cancelled() => generation != _generation || !_entries.containsKey(current) || _entries.containsKey(key);
      await SchedulerBinding.instance.endOfFrame;
      if (cancelled()) {
        return;
      }
      final TiledRenderer renderer = await load(key);
      var stored = false;
      try {
        if (cancelled()) {
          return;
        }
        if (maxBytes != null && reserved + renderer.textureBytes > maxBytes!) {
          continue;
        }
        await SchedulerBinding.instance.endOfFrame;
        if (cancelled() || !await renderer.warm(budget: budget, cancelled: cancelled)) {
          return;
        }
        _evict(() => _entries.length >= capacity || maxBytes != null && textureBytes + renderer.textureBytes > maxBytes!, wanted);
        _entries[key] = renderer;
        reserved += renderer.textureBytes;
        wanted.add(key);
        stored = true;
      } finally {
        if (!stored) {
          renderer.dispose();
        }
      }
    }
  }

  /// The renderer of [key], marked as recently used.
  TiledRenderer? operator [](K key) {
    final TiledRenderer? hit = _entries.remove(key);
    if (hit != null) {
      _entries[key] = hit;
    }
    return hit;
  }

  /// Keeps [renderer], releasing the least recently used one when full.
  void operator []=(K key, TiledRenderer renderer) {
    _generation++;
    final TiledRenderer? previous = _entries.remove(key);
    if (!identical(previous, renderer)) {
      previous?.dispose();
    }
    _entries[key] = renderer;
    _evict(() => _entries.length > capacity || _entries.length > 1 && maxBytes != null && textureBytes > maxBytes!, {key});
  }

  /// Releases every renderer.
  void clear() {
    _generation++;
    _pinned.clear();
    for (final TiledRenderer r in _entries.values) {
      r.dispose();
    }
    _entries.clear();
  }
}
