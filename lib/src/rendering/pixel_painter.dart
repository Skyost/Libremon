import 'dart:math';
import 'dart:ui';

/// Source-pixel primitives and reusable pictures for one map recording.
class PixelPainter {
  /// Starts with the supplied drawing target.
  PixelPainter(Canvas canvas) : _target = canvas;

  Canvas _target;

  /// Active target, including nested stamps and raised sprites.
  Canvas get canvas => _target;

  final _paint = Paint()..isAntiAlias = false;
  final _stamps = <(String, int), Picture>{};

  /// Temporarily redirects the same drawing primitives to a local picture.
  /// The caller owns the returned picture. Failed recordings are discarded.
  Picture record(void Function() paint, {Offset origin = Offset.zero}) {
    final Canvas parent = _target;
    final recorder = PictureRecorder();
    _target = Canvas(recorder)..translate(-origin.dx, -origin.dy);
    try {
      paint();
      return recorder.endRecording();
    } finally {
      _target = parent;
      if (recorder.isRecording) {
        recorder.endRecording().dispose();
      }
    }
  }

  /// Reuses a drawing identified by [kind] and [variant] within this map.
  void stamp(String kind, int variant, int x, int y, void Function() paint) {
    final Picture picture = _stamps.putIfAbsent((kind, variant), () => record(paint));
    canvas.save();
    try {
      canvas.translate(x.toDouble(), y.toDouble());
      canvas.drawPicture(picture);
    } finally {
      canvas.restore();
    }
  }

  /// Releases the painter's cached stamps, leaving the target with its owner.
  void dispose() {
    for (final Picture picture in _stamps.values) {
      picture.dispose();
    }
    _stamps.clear();
  }

  /// Draws a rectangle with integer bounds. Colours are packed RGB.
  void block(int x, int y, int width, int height, int rgb, [int opacity = 255]) {
    if (width <= 0 || height <= 0) {
      return;
    }
    canvas.drawRect(
      Rect.fromLTWH(x.toDouble(), y.toDouble(), width.toDouble(), height.toDouble()),
      _paint..color = Color((opacity << 24) | rgb),
    );
  }

  /// Draws a pixel-aligned ellipse as horizontal runs.
  void oval(int x, int y, int rx, int ry, int rgb, [int opacity = 255]) {
    for (int j = -ry; j <= ry; j++) {
      final int dx = (rx * sqrt(1 - j * j / (ry + .4) / (ry + .4))).round();
      block(x - dx, y + j, dx * 2 + 1, 1, rgb, opacity);
    }
  }

  /// Draws a recessed panel with one-pixel borders.
  void panel(int x, int y, int width, int height, int rim, int fill, int lip, int shade) {
    block(x, y, width, height, rim);
    block(x + 1, y + 1, width - 2, height - 2, fill);
    block(x + 1, y + 1, width - 2, 1, lip);
    block(x + 1, y + height - 2, width - 2, 1, shade);
  }
}
