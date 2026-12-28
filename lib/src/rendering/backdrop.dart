import 'dart:math';
import 'dart:ui';

/// A plane of a [ParallaxBackdrop].
class BackdropLayer {
  /// Detailed scenery rasterised once, then shifted by [parallax] times the
  /// camera pan. [paint] receives a canvas in art pixels and the width of
  /// the backdrop in art pixels, margins included.
  const BackdropLayer.still(
    this.name,
    this.parallax,
    void Function(Canvas canvas, double width) paint,
  ) : _still = paint,
      _live = null;

  /// Animated content painted every frame, such as water, weather or the
  /// combatants. [paint] receives the screen canvas, its size and the pan.
  const BackdropLayer.live(this.name, void Function(Canvas canvas, Size size, double pan) paint) : parallax = 0, _still = null, _live = paint;

  /// Identifies the layer in the cache.
  final String name;

  /// How much the layer follows the pan, 0 for the sky, 1 for the ground.
  final double parallax;
  final void Function(Canvas, double)? _still;
  final void Function(Canvas, Size, double)? _live;

  /// Whether the layer is drawn once and cached.
  bool get still => _still != null;
}

/// A battle backdrop made of planes drawn back to front.
///
/// Still planes are rasterised once at a resolution of [artHeight] pixels,
/// so detailed pixel art costs one image draw per frame, then composed with
/// the live planes. The cache is rebuilt when [key] or the width changes.
class ParallaxBackdrop {
  /// Backdrops drawn for art [artHeight] pixels high, with [margin] pixels to pan.
  ParallaxBackdrop({this.artHeight = 240, this.margin = 48, this.minColumns = 64, this.maxColumns = 4096})
    : assert(artHeight > 0 && margin >= 0 && minColumns > 0 && minColumns <= maxColumns, 'Expected artHeight > 0 && margin >= 0 && minColumns > 0 && minColumns <= maxColumns');

  /// Minimum horizontal raster resolution.
  final int minColumns;

  /// Maximum horizontal raster resolution.
  final int maxColumns;

  /// Horizontal pixel count at the current aspect ratio.
  int columnsFor(Size size) => (size.width / (size.height / artHeight)).ceil().clamp(minColumns, maxColumns);

  /// Height of the art, in art pixels. The width follows the screen.
  final int artHeight;

  /// Art pixels added on both sides, so a pan never shows an edge.
  final int margin;

  Object? _key;
  final _images = <String, Image>{};

  /// Borrowed for reflections during this draw. Do not retain or dispose.
  Image? cachedLayer(String name) => _images[name];

  /// Draws [layers] over [size]. [pan] is the camera shift in screen
  /// pixels: a plane moves by `pan * parallax`.
  void draw(Canvas canvas, Size size, List<BackdropLayer> layers, {Object? key, double pan = 0}) {
    if (size.isEmpty) {
      return;
    }
    final int columns = columnsFor(size);
    final (Object?, int, int) cacheKey = (key, columns, artHeight);
    if (_key != cacheKey) {
      dispose();
      for (final BackdropLayer layer in layers.where((l) => l.still)) {
        final double width = columns + 2.0 * margin;
        final recorder = PictureRecorder();
        layer._still!(Canvas(recorder), width);
        final Picture picture = recorder.endRecording();
        _images[layer.name] = picture.toImageSync(width.ceil(), artHeight);
        picture.dispose();
      }
      _key = cacheKey;
    }
    final double scale = size.width / columns;
    final pen = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    for (final layer in layers) {
      final Image? image = _images[layer.name];
      if (image == null) {
        layer._live?.call(canvas, size, pan);
        continue;
      }
      final double shift = (pan * layer.parallax).clamp(-margin * scale, margin * scale);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(shift - margin * scale, 0, image.width * scale, max(1, size.height)),
        pen,
      );
    }
  }

  /// Releases the cached layers.
  void dispose() {
    for (final Image image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _key = null;
  }
}
