/// The four presentation tracks share the same simulation time.
enum StageChannel {
  /// One-shot sounds or a music change.
  sound,

  /// Sprite or object animation.
  animation,

  /// Changes to local or scene lighting.
  light,

  /// Start a pan, zoom or shake.
  camera,
}

/// A timed trigger. Equal timestamps preserve declaration order.
class StageMarker {
  /// [fire] may also start an animation owned by the renderer.
  const StageMarker(this.at, this.channel, this.fire);

  /// Local seconds from the start of this beat.
  final double at;

  /// Track for optional filtering.
  final StageChannel channel;

  /// A one-shot event.
  final void Function() fire;
}

/// Playback cursor for a scene. There are no timers outside the host clock.
class StageTimeline {
  /// Compile markers without changing the order of simultaneous events.
  StageTimeline(Iterable<StageMarker> markers, {this.enabled}) {
    final List<(int, StageMarker)> sorted = markers.indexed.toList();
    for (final (_, marker) in sorted) {
      if (marker.at < 0 || !marker.at.isFinite) {
        throw ArgumentError('Invalid cue time');
      }
    }
    sorted.sort((a, b) {
      final int byTime = a.$2.at.compareTo(b.$2.at);
      return byTime == 0 ? a.$1.compareTo(b.$1) : byTime;
    });
    _markers = sorted.map((e) => e.$2).toList();
  }

  /// Gate presentation tracks without changing the clock.
  final bool Function(StageChannel)? enabled;
  late final List<StageMarker> _markers;
  int _next = 0;

  /// Time of the last marker.
  double get duration => _markers.lastOrNull?.at ?? 0;

  /// Next event boundary for precise sub-frame stepping.
  double? get next => _next < _markers.length ? _markers[_next].at : null;

  /// Drain all crossed events exactly once. Repeating a time is safe.
  void through(double age) {
    if (!age.isFinite || age < 0) {
      throw RangeError.value(age);
    }
    while (_next < _markers.length && _markers[_next].at <= age) {
      final StageMarker event = _markers[_next++];
      if (enabled?.call(event.channel) ?? true) {
        event.fire();
      }
    }
  }

  /// Ignore every unconsumed cue.
  void cancel() => _next = _markers.length;
}
