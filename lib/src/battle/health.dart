import 'dart:math';

/// Proposed health transition. No change is applied until [resolve].
final class HealthChange {
  /// Set health to a specific non-negative value, for example a forced defeat.
  HealthChange(this.before, this.after) {
    if (before < 0 || after < 0) {
      throw ArgumentError('Negative health');
    }
  }

  /// Apply damage, stopping at zero. A game can require a [minimum] hit.
  factory HealthChange.damage(int before, int amount, {int minimum = 0}) {
    RangeError.checkNotNegative(minimum, 'minimum');
    return HealthChange(before, max(0, before - max(minimum, amount)));
  }

  /// Heal without exceeding [maximum]. Reviving is opt-in.
  factory HealthChange.heal(int before, int amount, int maximum, {bool revive = false}) {
    RangeError.checkValueInInterval(before, 0, maximum, 'before');
    return HealthChange(before, before == 0 && !revive ? 0 : min(maximum, before + max(0, amount)));
  }

  /// Health before this change.
  final int before;

  /// Health after clamping.
  final int after;

  /// Signed change, positive for healing.
  int get delta => after - before;

  /// True only when the transition takes a living combatant to zero.
  bool get defeated => before > 0 && after == 0;

  /// Skip no-ops. Wrap the write and defeat reaction in the same event scope.
  void resolve({
    required void Function(int) write,
    required void Function() onDefeat,
    void Function(void Function() apply)? scope,
  }) {
    if (before == after) {
      return;
    }
    void apply() {
      write(after);
      if (defeated) {
        onDefeat();
      }
    }

    if (scope == null) {
      apply();
    } else {
      scope(apply);
    }
  }
}
