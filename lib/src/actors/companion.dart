import 'dart:math';

/// Current companion and surroundings. Each game chooses its own scale.
class CompanionContext<E> {
  /// [events] can include recent interactions and persistent milestones.
  const CompanionContext({required this.environment, required this.hour, required this.mood, required this.bond, required this.health, this.events = const {}});

  /// Environment, including terrain and weather.
  final E environment;

  /// Local game hour.
  final double hour;

  /// Current mood.
  final int mood;

  /// Relationship value.
  final int bond;

  /// Remaining fraction of health.
  final double health;

  /// Known story or interaction markers.
  final Set<String> events;
}

/// One conditional reaction. Probabilities are tested in author priority order.
class CompanionReaction<C, T> {
  /// The first eligible reaction to pass its probability check wins.
  const CompanionReaction(this.action, {this.when, this.percent = 100});

  /// Animation, dialogue or other reaction identifier.
  final T action;

  /// Optional context check.
  final bool Function(C)? when;

  /// Integer probability out of one hundred.
  final int percent;

  /// Select using one independent draw for each eligible row, including 100%.
  static R choose<S, R>(S state, Iterable<CompanionReaction<S, R>> choices, Random rng, {required R fallback}) {
    for (final CompanionReaction<S, R> rule in choices) {
      if (rule.percent < 0 || rule.percent > 100) {
        throw RangeError.value(rule.percent);
      }
      if ((rule.when?.call(state) ?? true) && rng.nextInt(100) < rule.percent) {
        return rule.action;
      }
    }
    return fallback;
  }
}
