import 'dart:math';

/// Step-based random encounters for one area. A new instance starts the
/// grace period again.
///
/// Each eligible step first checks the walking [pace], then the area [rate].
/// Both are percentages. Steps inside the grace period draw nothing.
class EncounterSteps<D extends Object> {
  /// Encounters after [grace] safe steps, guided after [guidedAfter].
  EncounterSteps({this.grace = 3, this.guidedAfter = 4, this.reversalBonus});

  /// Steps taken in the area before any encounter can happen.
  final int grace;

  /// Eligible steps after which a guided encounter always happens.
  final int guidedAfter;

  /// Extra pace granted after a number of direction reversals, so that
  /// pacing back and forth finds encounters sooner. None by default.
  final int Function(int reversals)? reversalBonus;

  int _walked = 0;
  int _eligible = 0;
  int _reversals = 0;
  D? _previous;

  /// Counts a step and returns whether an encounter starts.
  bool roll({
    required Random random,
    required bool eligible,
    required int Function() rate,
    required D direction,
    required D opposite,
    required int pace,
    bool guided = false,
    int modifier = 0,
  }) {
    _walked++;
    if (!eligible) {
      return false;
    }
    _eligible++;
    if (_walked <= grace) {
      return false;
    }
    if (guided && _eligible >= guidedAfter) {
      return true;
    }
    final int chance = rate();
    if (chance <= 0) {
      return false;
    }
    if (opposite == _previous) {
      _reversals++;
    }
    _previous = direction;
    final int bonus = reversalBonus?.call(_reversals) ?? 0;
    return random.nextInt(100) < pace + bonus + modifier && random.nextInt(100) < chance;
  }
}
