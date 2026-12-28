import 'dart:math';

/// Result of a capture, independent of how it is shown.
typedef CaptureResult = ({bool caught, int shakes});

/// Independent checks, stopping at the first miss. Probabilities of zero
/// and one consume no draws. The integer threshold also supports replays.
class CaptureTrial {
  /// Configure an inclusive lower bound of zero and an exclusive success threshold.
  CaptureTrial(this.threshold, {this.range = 65536, this.checks = 4, this.maxShakes = 3}) {
    if (range <= 0 || range > 0x100000000 || checks <= 0 || maxShakes < 0 || threshold < 0 || threshold > range) {
      throw ArgumentError('Invalid capture parameters');
    }
  }

  /// A decreasing health curve, with the game's own rate and modifiers.
  /// Rounding happens before the status bonus and at each root.
  factory CaptureTrial.health({required int health, required int maximum, required int rate, double status = 1}) {
    if (maximum < 1 || health < 0 || health > maximum || rate < 0 || !status.isFinite || status < 0) {
      throw ArgumentError('Invalid health or rate');
    }
    final int value = ((3 * maximum - 2 * health) * rate ~/ (3 * maximum) * status).floor();
    if (value >= 255) {
      return CaptureTrial(65536);
    }
    if (value < 1) {
      return CaptureTrial(0);
    }
    return CaptureTrial(1048560 ~/ sqrt(sqrt(16711680 ~/ value).floor()).floor());
  }

  /// First losing draw.
  final int threshold;

  /// Number of possible draws per check.
  final int range;

  /// Checks required for a catch.
  final int checks;

  /// Maximum number of visible shakes.
  final int maxShakes;

  /// Exact probability of passing all checks.
  double get probability => pow(threshold / range, checks).toDouble();

  /// Resolve once using the caller's random stream.
  CaptureResult roll(Random random) {
    if (threshold == range) {
      return (caught: true, shakes: 0);
    }
    for (var i = 0; i < checks; i++) {
      if (threshold == 0 || random.nextInt(range) >= threshold) {
        return (caught: false, shakes: min(i, maxShakes));
      }
    }
    return (caught: true, shakes: min(checks, maxShakes));
  }
}

/// Animation clock in seconds. A game can skip it without rerolling.
class CaptureTiming {
  /// Timeline for an already resolved throw.
  CaptureTiming(this.shakes, this.caught, {this.hit = .48, this.close = .82, this.land = 1.27, this.period = .47});

  /// Visible shakes before revealing the result.
  final int shakes;

  /// Final outcome of this throw.
  final bool caught;

  /// Seconds before contact.
  final double hit;

  /// Seconds before the creature is hidden.
  final double close;

  /// Seconds before landing.
  final double land;

  /// Seconds between shakes.
  final double period;

  /// Elapsed time in seconds.
  double age = 0;

  /// First instant when the outcome is visible.
  double get reveal => land + shakes * period + .14;

  /// Total animation length in seconds.
  double get duration => reveal + (caught ? .79 : .47);

  /// Creature opacity throughout the animation.
  double get visibility {
    if (age < hit) {
      return 1;
    }
    if (!caught && age > reveal) {
      return ((age - reveal) / .2).clamp(0, 1);
    }
    return ((close - age) / (close - hit)).clamp(0, 1);
  }
}
