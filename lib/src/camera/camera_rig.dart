import 'dart:math';

/// A point in the two-dimensional world.
typedef CameraPoint = Point<double>;

/// Centre and scale for a single rendered frame.
typedef CameraPose = ({CameraPoint center, double zoom});

/// A centered camera in world units. The viewport is measured at zoom 1.
/// [pose] includes the transient shake and never feeds it back into tracking.
class CameraRig {
  /// Set viewport dimensions at unit zoom and optional world bounds.
  CameraRig({
    required CameraPoint viewport,
    CameraPoint center = const Point(0, 0),
    double zoom = 1,
    Rectangle<double>? bounds,
    this.minZoom = .1,
    this.maxZoom = 16,
  }) : _viewport = viewport,
       _bounds = bounds {
    if (!minZoom.isFinite || !maxZoom.isFinite || minZoom <= 0 || minZoom > maxZoom) {
      throw ArgumentError('Invalid zoom range');
    }
    resize(viewport);
    limit(bounds);
    jump(center, zoom: zoom);
  }

  CameraPoint _viewport;
  Rectangle<double>? _bounds;

  /// Smallest allowed magnification.
  final double minZoom;

  /// Largest allowed magnification.
  final double maxZoom;
  CameraPoint _center = const Point(0, 0);
  double _zoom = 1;
  CameraPoint Function()? _target;
  double _response = 0;
  CameraPose? _from;
  CameraPose? _to;
  double _duration = 0;
  double _age = 0;
  double _shakeTime = 0;
  double _shakeDuration = 0;
  double _amplitude = 0;
  double _frequency = 0;

  /// Whether a timed pan or zoom is in progress.
  bool get panning => _to != null;

  /// Clamped world centre without transient shake.
  CameraPoint get center => _center;

  /// Current magnification after clamping.
  double get zoom => _zoom;

  /// Update the logical viewport after a layout change.
  void resize(CameraPoint viewport) {
    if (!viewport.x.isFinite || !viewport.y.isFinite || viewport.x <= 0 || viewport.y <= 0) {
      throw ArgumentError.value(viewport);
    }
    if (_viewport == viewport) {
      return;
    }
    _viewport = viewport;
    _center = _clamp(_center);
  }

  /// Restrict the visible area to a world rectangle, or clear with null.
  void limit(Rectangle<double>? bounds) {
    if (bounds != null && (!bounds.left.isFinite || !bounds.top.isFinite || !bounds.right.isFinite || !bounds.bottom.isFinite || bounds.width <= 0 || bounds.height <= 0)) {
      throw ArgumentError.value(bounds);
    }
    _bounds = bounds;
    _center = _clamp(_center);
  }

  CameraPoint _clamp(CameraPoint p) {
    if (!p.x.isFinite || !p.y.isFinite) {
      throw ArgumentError.value(p);
    }
    final Rectangle<double>? b = _bounds;
    if (b == null) {
      return p;
    }
    return constrain(p, b, _viewport * (.5 / _zoom));
  }

  /// Follow [target] within [bounds], with possibly unequal distances from
  /// the focus to the leading (left, top) and trailing (right, bottom) edges.
  /// A small room cannot push the camera past the centre on either axis.
  static CameraPoint constrain(CameraPoint target, Rectangle<double> bounds, CameraPoint leading, {CameraPoint? trailing}) {
    final CameraPoint end = trailing ?? leading;
    double axis(double value, double low, double high, double before, double after) {
      final double half = (high - low) / 2;
      if (before >= half && after >= half) {
        return low + half;
      }
      return value.clamp(low + min(half, before), high - min(half, after));
    }

    return Point(
      axis(target.x, bounds.left, bounds.right, leading.x, end.x),
      axis(target.y, bounds.top, bounds.bottom, leading.y, end.y),
    );
  }

  double _scale(double zoom) {
    if (!zoom.isFinite || zoom <= 0) {
      throw ArgumentError.value(zoom);
    }
    return zoom.clamp(minZoom, maxZoom);
  }

  /// End following or panning at the current pose.
  void stop() {
    _from = _to = null;
    _target = null;
  }

  /// Immediately take control and place the camera.
  void jump(CameraPoint center, {double? zoom}) {
    stop();
    _zoom = _scale(zoom ?? _zoom);
    _center = _clamp(center);
  }

  /// A response of zero locks to the target, otherwise use exponential
  /// smoothing with a rate in inverse seconds.
  void follow(CameraPoint Function() target, {double response = 0}) {
    if (!response.isFinite || response < 0) {
      throw ArgumentError.value(response);
    }
    stop();
    _target = target;
    _response = response;
    if (response == 0) {
      _center = _clamp(target());
    }
  }

  /// A pan takes control until [follow] is called again.
  void pan(CameraPoint center, {double seconds = .4, double? zoom}) {
    if (!seconds.isFinite || seconds < 0) {
      throw ArgumentError.value(seconds);
    }
    if (seconds == 0) {
      return jump(center, zoom: zoom);
    }
    if (!center.x.isFinite || !center.y.isFinite) {
      throw ArgumentError.value(center);
    }
    _target = null;
    _from = (center: _center, zoom: _zoom);
    _to = (center: center, zoom: _scale(zoom ?? _zoom));
    _age = 0;
    _duration = seconds;
  }

  /// Fit a world rectangle with padding on each side in viewport pixels.
  void frame(Rectangle<double> scene, {double padding = 0, double seconds = .4}) {
    if (!padding.isFinite || padding < 0 || 2 * padding >= min(_viewport.x, _viewport.y) || scene.width <= 0 || scene.height <= 0) {
      throw ArgumentError('Invalid framing rectangle or padding');
    }
    pan(
      Point(scene.left + scene.width / 2, scene.top + scene.height / 2),
      seconds: seconds,
      zoom: min(
        (_viewport.x - 2 * padding) / scene.width,
        (_viewport.y - 2 * padding) / scene.height,
      ),
    );
  }

  /// Decaying, deterministic screen-space vibration. No gameplay RNG draws.
  void shake({double amplitude = 4, double seconds = .25, double frequency = 19}) {
    if ([amplitude, seconds, frequency].any((n) => !n.isFinite || n < 0)) {
      throw ArgumentError('Invalid shake');
    }
    _amplitude = amplitude;
    _shakeDuration = seconds;
    _frequency = frequency;
    _shakeTime = 0;
  }

  /// Current frame, including bounded shake.
  CameraPose get pose {
    if (_shakeTime >= _shakeDuration) {
      return (center: _center, zoom: _zoom);
    }
    final double radius = _amplitude * (1 - _shakeTime / _shakeDuration) / _zoom;
    final double phase = 2 * pi * _frequency * _shakeTime;
    return (
      center: _clamp(_center + Point(sin(phase) * radius, sin(phase * 1.7) * radius)),
      zoom: _zoom,
    );
  }

  /// Advance tracking, interpolation and shake by elapsed seconds.
  void tick(double dt) {
    if (!dt.isFinite || dt < 0) {
      throw ArgumentError.value(dt);
    }
    _shakeTime = min(_shakeTime + dt, _shakeDuration);
    final CameraPose? to = _to;
    if (to != null) {
      _age = min(_age + dt, _duration);
      final double x = _age / _duration;
      final double t = x * x * (3 - 2 * x);
      final CameraPose from = _from!;
      _zoom = from.zoom + (to.zoom - from.zoom) * t;
      _center = _clamp(from.center + (to.center - from.center) * t);
      if (_age == _duration) {
        jump(to.center, zoom: to.zoom);
      }
    } else if (_target != null) {
      final CameraPoint destination = _clamp(_target!());
      final double k = _response == 0 ? 1.0 : 1 - exp(-_response * dt);
      _center = _clamp(_center + (destination - _center) * k);
    }
  }
}
