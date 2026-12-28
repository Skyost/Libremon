import 'dart:ui';

import 'package:libremon/src/rendering/frame_slices.dart';
import 'package:libremon/src/tiled/block_canvas.dart';

/// Records a layer in bounded steps. A caller can finish the same recording
/// synchronously if the camera reaches it before the preload completes.
class TileRecording {
  /// [record] yields at checkpoints, including while scanning empty cells.
  TileRecording(Iterable<void> Function(Canvas) record) : _recorder = PictureRecorder(), _blocks = null {
    _slices = FrameSlices(record(Canvas(_recorder!)));
  }

  /// Records a map of [size] map pixels in blocks of [block] pixels, with a
  /// [BlockCanvas], to rasterise texture windows from [TileBlocks]. [record]
  /// draws the whole map as usual. Call [finishBlocks] at the end.
  TileRecording.blocks(Size size, Iterable<void> Function(Canvas) record, {int block = 512}) : _recorder = null, _blocks = BlockCanvas(size, block: block) {
    _slices = FrameSlices(record(_blocks!));
  }

  /// Default time slice for a speculative layer.
  static const frameBudget = Duration(microseconds: 1500);
  final PictureRecorder? _recorder;
  final BlockCanvas? _blocks;
  late final FrameSlices _slices;

  bool get _open => _recorder?.isRecording ?? _blocks!.isRecording;

  /// Whether all drawing operations have been recorded.
  bool get done => _slices.done;

  /// Advances at least one step, or runs to completion without a budget.
  bool advance({Duration? budget}) {
    if (!_open) {
      throw StateError('The recording has been closed');
    }
    return _slices.advance(budget: budget);
  }

  /// Records within [budget] per frame until done, or until [cancelled]
  /// becomes true between two frames.
  Future<bool> run({Duration budget = frameBudget, bool Function()? cancelled}) {
    if (!_open) {
      throw StateError('The recording has been closed');
    }
    return _slices.run(budget: budget, cancelled: cancelled);
  }

  /// Transfers ownership of the complete picture to the caller.
  Picture finish() {
    if (!done || !_open || _recorder == null) {
      throw StateError('No finished layer');
    }
    return _recorder.endRecording();
  }

  /// Transfers ownership of the complete blocks of a [TileRecording.blocks]
  /// to the caller.
  TileBlocks finishBlocks() {
    if (!done || !_open || _blocks == null) {
      throw StateError('No finished blocks');
    }
    return _blocks.finish();
  }

  /// Drops an incomplete recording.
  void cancel() {
    if (_recorder?.isRecording ?? false) {
      _recorder!.endRecording().dispose();
    }
    _blocks?.cancel();
  }
}

/// Removes the oldest unpinned textures until the active set fits.
/// [release] removes the key from [oldestFirst] and disposes its resources.
void trimTextures<K>(Iterable<K> oldestFirst, {required bool Function() overBudget, required bool Function(K) pinned, required void Function(K) release}) {
  while (overBudget()) {
    final K? victim = oldestFirst.where((key) => !pinned(key)).firstOrNull;
    if (victim == null) {
      return;
    }
    release(victim);
  }
}

/// Chooses a contiguous texture covering the visible blocks of a large map.
/// Keeping the blocks in one texture preserves nearest-neighbour sampling at
/// fractional zoom and lets lighting read the normals with a single sampler.
Rect tileWindow(Size map, Rect view, {double block = 512, double margin = 96, Rect? current}) {
  if (!block.isFinite || block <= 0 || !margin.isFinite || margin < 0) {
    throw ArgumentError('Invalid tile window dimensions');
  }
  final Rect bounds = Offset.zero & map;
  final Rect visible = view.intersect(bounds);
  if (visible.isEmpty) {
    return Rect.zero;
  }
  // Wait until the guard band is nearly exhausted before moving either edge.
  final Rect guard = visible.inflate(margin / 4).intersect(bounds);
  if (current != null && current.intersect(guard) == guard && current.intersect(bounds) == current) {
    return current;
  }
  final Rect next = visible.inflate(margin);
  return Rect.fromLTRB(
    (next.left / block).floor() * block,
    (next.top / block).floor() * block,
    (next.right / block).ceil() * block,
    (next.bottom / block).ceil() * block,
  ).intersect(bounds);
}

/// Rasterises a non-empty, pixel-aligned region of an existing recording.
Image rasterizeWindow(Picture source, Rect region) {
  final recorder = PictureRecorder();
  Canvas(recorder)
    ..translate(-region.left, -region.top)
    ..drawPicture(source);
  final Picture cropped = recorder.endRecording();
  try {
    return cropped.toImageSync(region.width.ceil(), region.height.ceil());
  } finally {
    cropped.dispose();
  }
}

/// Rasterises vector decorations in a stable local coordinate system per
/// block. Even an integer translation can affect aliased oval and path edges.
/// Reuse the overlapping part of the old window when the camera moves.
Image rasterizeBlocks(Picture source, Rect region, {int block = 512, (Image, Rect)? previous}) {
  if (block <= 0) {
    throw ArgumentError.value(block, 'block');
  }
  if (region.width <= block && region.height <= block) {
    return rasterizeWindow(source, region);
  }
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final ink = Paint()..isAntiAlias = false;
  final Rect retained = previous?.$2.intersect(region) ?? Rect.zero;
  if (!retained.isEmpty) {
    canvas.drawImageRect(previous!.$1, retained.shift(-previous.$2.topLeft), retained.shift(-region.topLeft), ink);
  }
  for (double y = region.top; y < region.bottom; y += block) {
    for (double x = region.left; x < region.right; x += block) {
      final Rect tile = Rect.fromLTWH(x, y, block.toDouble(), block.toDouble()).intersect(region);
      if (retained.intersect(tile) == tile) {
        continue;
      }
      final Image image = rasterizeWindow(source, tile);
      canvas.drawImage(image, tile.topLeft - region.topLeft, ink);
      image.dispose();
    }
  }
  final Picture result = recorder.endRecording();
  try {
    return result.toImageSync(region.width.ceil(), region.height.ceil());
  } finally {
    result.dispose();
  }
}
