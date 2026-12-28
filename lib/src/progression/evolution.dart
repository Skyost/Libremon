/// A reusable condition with short-circuit composition. Predicates must be pure.
class Condition<C> {
  /// Wrap a predicate that does not mutate the context.
  const Condition(this.test);

  /// Underlying predicate for custom composition.
  final bool Function(C) test;

  /// Evaluate this condition on one snapshot.
  bool call(C context) => test(context);

  /// Require both predicates, stopping after the first failure.
  Condition<C> operator &(Condition<C> other) => Condition((c) => test(c) && other(c));

  /// Accept either predicate, stopping after the first success.
  Condition<C> operator |(Condition<C> other) => Condition((c) => test(c) || other(c));

  /// A condition that reverses this result.
  Condition<C> get not => Condition((c) => !test(c));
}

/// Standard facts for a creature. Games may also use their own context type.
class EvolutionFacts<S extends Object> {
  /// Capture the facts needed for one evolution decision.
  EvolutionFacts({
    required this.level,
    this.item,
    this.heldItem,
    this.location,
    Map<String, int> stats = const {},
    Iterable<S>? party,
  }) : stats = Map.unmodifiable(stats),
       party = Set.unmodifiable(party ?? <S>[]);

  /// Current level at evaluation time.
  final int level;

  /// Item actively used on the creature, if any.
  final Object? item;

  /// Item carried by the creature.
  final Object? heldItem;

  /// Game-defined location or region.
  final Object? location;

  /// Named stats available to branch predicates.
  final Map<String, int> stats;

  /// Species present in the team.
  final Set<S> party;
}

/// One destination and its eligibility condition.
class EvolutionRule<S extends Object, C> {
  /// Pair a target species with a predicate.
  const EvolutionRule(this.target, this.when);

  /// Species offered if the condition succeeds.
  final S target;

  /// Eligibility predicate evaluated on the supplied context.
  final Condition<C> when;
}

/// Ordered branches, evaluated without spending items or changing the creature.
class EvolutionTable<S extends Object, C> {
  /// Store the branches in tie-breaking order.
  EvolutionTable(Iterable<EvolutionRule<S, C>> rules) : rules = List.unmodifiable(rules);

  /// Candidate destinations and their requirements.
  final List<EvolutionRule<S, C>> rules;

  /// Yield every matching branch in declaration order.
  Iterable<S> options(C facts) sync* {
    for (final EvolutionRule<S, C> rule in rules) {
      if (rule.when(facts)) {
        yield rule.target;
      }
    }
  }

  /// First matching species, or null if none qualify.
  S? resolve(C facts) => options(facts).firstOrNull;
}
