import 'dart:math';

/// Continuous field motion sampled in tiles and seconds. No frame counters
/// or random draws, including when a patch of terrain returns to view.
abstract final class AmbientMotion {
  /// A gust travels east and slightly south. A small secondary wave keeps
  /// adjacent patches of leaves from moving in lockstep.
  static double wind(double time, double x, double z) {
    final double t = time - x * .24 - z * .093;
    final double front = .56 + .44 * sin(.83 * t + .33 * sin(1.47 * t));
    return front * (.75 * sin(1.91 * t) + .25 * sin(4.29 * t + z * .41));
  }

  /// Integrated wind speed. The derivative stays positive, even hours
  /// into a session. Multiplying elapsed time by a varying speed would jump.
  static double rotorTime(double time, double x, double z) {
    final double t = time - x * .24 - z * .093;
    return time - .42 * cos(.83 * t) - .061 * cos(1.91 * t);
  }

  /// Normalized age of a recurring event, or null between appearances.
  static double? event(double time, double period, double duration, {double delay = 0}) {
    assert(period >= duration && duration > 0, 'Duration must be positive and fit within one period');
    final double age = (time - delay) % period;
    return age < duration ? age / duration : null;
  }
}
