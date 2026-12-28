import 'dart:math';

/// Result at the time of input, evaluated against the simulation clock.
enum ReflexResult {
  /// Input before the signal.
  early,

  /// Input while the window is open.
  success,

  /// Input at or after the deadline.
  late,

  /// No signal was scheduled.
  absent,
}

/// A timed challenge with optional random delay and a half-open input window.
class ReflexWindow {
  /// [signal] is null for a cast with no bite.
  ReflexWindow(this.signal, this.duration, {this.timeout = 4.36}) {
    if (signal != null && (!signal!.isFinite || signal! < 0) || duration <= 0 || !duration.isFinite || timeout < 0 || !timeout.isFinite) {
      throw ArgumentError('Invalid response window');
    }
  }

  /// Schedule a discrete cue without drawing for an empty encounter.
  static double? schedule(Random rng, {required bool present, required double delay, required int slots, double interval = 1}) => present ? delay + rng.nextInt(slots) * interval : null;

  /// First acceptable simulation time.
  final double? signal;

  /// Seconds available to react, including difficulty bonuses.
  final double duration;

  /// Wait for a missed encounter.
  final double timeout;

  /// First instant of timeout.
  double get deadline => signal == null ? timeout : signal! + duration;

  /// Evaluate once or use as a read-only preview.
  ReflexResult at(double age) {
    final double? start = signal;
    if (start == null) {
      return ReflexResult.absent;
    }
    if (age < start) {
      return ReflexResult.early;
    }
    return age < deadline ? ReflexResult.success : ReflexResult.late;
  }
}
