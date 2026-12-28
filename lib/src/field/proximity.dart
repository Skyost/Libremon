import 'package:libremon/src/field/facing.dart';

/// Direction and grid distance to a point of interest.
class ProximitySignal {
  /// The offset points from the observer to the target.
  const ProximitySignal(this.offset, {this.bands = const [0, 1, 3, 7, 13]});

  /// Signed grid displacement.
  final Cell offset;

  /// Maximum distances in increasing order.
  final List<int> bands;

  /// Manhattan distance.
  int get distance => offset.x.abs() + offset.y.abs();

  /// Strength decreases with each boundary crossed.
  int get strength => bands.where((n) => distance <= n).length;

  /// Cardinal component along the dominant axis.
  Facing? get direction => distance == 0
      ? null
      : offset.x.abs() >= offset.y.abs()
      ? offset.x > 0
            ? Facing.right
            : Facing.left
      : offset.y > 0
      ? Facing.down
      : Facing.up;

  /// Pitch and gain for a distance-dependent sound.
  static ({double speed, double gain}) tone(int strength, {double baseSpeed = .8, double pitchStep = .12, double baseGain = .18, double gainStep = .16}) =>
      (speed: baseSpeed + pitchStep * strength, gain: baseGain + gainStep * strength);

  /// Keep input order on distance ties. The scan radius applies on both axes.
  static Cell? nearestOffset<T>(Cell observer, Map<Cell, T> points, {required int radius, required bool Function(T) available}) {
    Cell? best;
    int limit = radius * 2 + 1;
    for (final MapEntry<Cell, T> entry in points.entries) {
      final Cell d = entry.key - observer;
      final int distance = d.x.abs() + d.y.abs();
      if (d.x.abs() > radius || d.y.abs() > radius || distance >= limit || !available(entry.value)) {
        continue;
      }
      limit = distance;
      best = d;
    }
    return best;
  }
}
