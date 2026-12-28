/// A counter that ticks only on accepted steps. The saved position is
/// independent of the current period, which may change with the calendar.
class StepCounter {
  /// Create a fresh counter or resume from saved progress.
  StepCounter([this.value = 0]) {
    if (value < 0) {
      throw ArgumentError.value(value);
    }
  }

  /// Current tick count.
  int value;

  /// True once per period, resetting the counter on that step.
  bool advance(int period) {
    if (period <= 0) {
      throw ArgumentError.value(period);
    }
    if (++value < period) {
      return false;
    }
    value = 0;
    return true;
  }

  /// Count down and report expiration exactly once.
  bool expire() => value > 0 && --value == 0;
}

/// Each rule returns true only when it took control (a cutscene, battle
/// or dialogue). Later effects do not run on the same step.
class StepSequence<C> {
  /// Register effects in priority order.
  StepSequence(Iterable<bool Function(C)> effects) : _effects = List.unmodifiable(effects);
  final List<bool Function(C)> _effects;

  /// Evaluate effects through the first one that takes control.
  bool run(C context) {
    for (final bool Function(C) effect in _effects) {
      if (effect(context)) {
        return true;
      }
    }
    return false;
  }
}
