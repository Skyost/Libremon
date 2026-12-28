import 'dart:ui';

/// Final lighting target. Native resolution draws straight to the screen.
/// A static menu can keep one lit frame while its own UI stays live.
class LightingOutput {
  Image? _still;
  (Size, double, double)? _key;
  final _shaderPaint = Paint();
  final _copy = Paint()..isAntiAlias = false;

  /// Runs [paint] in logical coordinates, unless the background is frozen
  /// at the same size, screen density and render scale. The overlay and
  /// input coordinates are independent of these temporary texture sizes.
  void render(
    Canvas canvas,
    Size size, {
    required double pixelRatio,
    required double scale,
    required bool frozen,
    required void Function(Canvas canvas, Paint shaderPaint) paint,
  }) {
    if (!frozen || _key != (size, pixelRatio, scale)) {
      clear();
    }
    if (scale == 1 && !frozen) {
      paint(canvas, _shaderPaint);
      return;
    }
    final Image frame;
    if (_still case final image?) {
      frame = image;
    } else {
      final int width = (size.width * pixelRatio * scale).ceil();
      final int height = (size.height * pixelRatio * scale).ceil();
      final rec = PictureRecorder();
      final target = Canvas(rec)..scale(width / size.width, height / size.height);
      paint(target, _shaderPaint);
      final Picture picture = rec.endRecording();
      try {
        frame = picture.toImageSync(width, height);
      } finally {
        picture.dispose();
      }
      if (frozen) {
        _key = (size, pixelRatio, scale);
        _still = frame;
      }
    }
    canvas.drawImageRect(
      frame,
      Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
      Offset.zero & size,
      _copy..filterQuality = scale == 1 ? FilterQuality.none : FilterQuality.low,
    );
    if (!frozen) {
      frame.dispose();
    }
  }

  /// Drop the cached view on a scene change or when closing the game.
  void clear() {
    _still?.dispose();
    _still = null;
    _key = null;
  }
}

/// A half-resolution depth and actor mask. Even when blur is disabled,
/// lighting uses it to protect actors from fog, distortion and shadows.
class DepthMask {
  PictureRecorder? _recorder;
  Canvas? _canvas;
  Image? _black;
  final _ink = Paint()..filterQuality = FilterQuality.none;

  /// Allocates the mask only when the first sprite or shape is registered.
  Canvas get canvas => _canvas ??= Canvas(_recorder = PictureRecorder())
    ..scale(.5)
    ..drawColor(const Color(0xff000000), BlendMode.src);

  /// Recorder for tools which need to inspect the mask directly.
  PictureRecorder get recorder {
    canvas;
    return _recorder!;
  }

  /// Reset before recording the next scene.
  void start() {
    if (_recorder?.isRecording ?? false) {
      _recorder!.endRecording().dispose();
    }
    _recorder = null;
    _canvas = null;
  }

  /// Encodes ground height, protection and coverage.
  Color tint(double contact, {bool sharp = false, double opacity = 1}) => Color.fromARGB((255 * opacity).round(), (contact * 255).round().clamp(0, 255), sharp ? 255 : 0, 255);

  /// Paints the silhouette of a sprite.
  void sprite(Image image, Rect src, Rect dst, Color color) {
    if (_lastColor != color) {
      _lastColor = color;
      _ink.colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    }
    canvas.drawImageRect(image, src, dst, _ink);
  }

  Color? _lastColor;

  /// Returns an owned texture to dispose after drawing. Empty scenes share
  /// a single black texel instead of allocating a screen-sized layer.
  Image finish(Size size) {
    final bool empty = _recorder == null;
    if (empty && _black != null) {
      return _black!.clone();
    }
    final Picture picture = recorder.endRecording();
    try {
      if (empty) {
        _black = picture.toImageSync(1, 1);
        return _black!.clone();
      }
      return picture.toImageSync((size.width / 2).ceil(), (size.height / 2).ceil());
    } finally {
      picture.dispose();
    }
  }

  /// Releases the fallback texture and any unfinished recording.
  void dispose() {
    start();
    _black?.dispose();
    _black = null;
  }
}

/// Adjusts only the final lighting pass, targeting a 60 Hz frame budget.
/// A slow window can lower quality once. Require three comfortable windows
/// before increasing it, so isolated stalls and borderline frames do not flicker.
class AdaptiveResolution {
  static const _steps = [.5, .625, .75, .875, 1.0];
  int _level = _steps.length - 1;
  int _samples = 0;
  int _slow = 0;
  int _spare = 0;
  int _comfortable = 0;

  /// Scale to use while automatic resolution is enabled.
  double get scale => _steps[_level];

  /// Feed one completed raster duration from a moving scene.
  void sample(Duration raster) {
    final int micros = raster.inMicroseconds;
    if (micros <= 0) {
      return;
    }
    if (micros > 16667) {
      _slow++;
    }
    if (micros < 10500) {
      _spare++;
    }
    if (++_samples < 60) {
      return;
    }
    _comfortable = _spare >= 54 && _slow <= 2 ? _comfortable + 1 : 0;
    if (_slow >= 12 && _level > 0) {
      _level--;
    } else if (_comfortable >= 3 && _level + 1 < _steps.length) {
      _level++;
      _comfortable = 0;
    }
    _samples = _slow = _spare = 0;
  }
}
