import 'dart:math';

/// One option of a [StrategyPlanner]: an action and its target.
typedef PlannedChoice<A, T> = ({A action, T target});

/// A way of judging options. [score] returns an adjustment to add to the
/// score, null when the strategy has no opinion, or
/// [double.negativeInfinity] to rule the option out.
class Strategy<A, T, C> {
  /// A named strategy.
  const Strategy(this.name, double? Function(PlannedChoice<A, T>, C) score) : _flat = score, _running = null;

  /// An adjustment that can inspect the accumulated score. Useful for
  /// scripts that clamp or multiply a score between successive layers.
  const Strategy.running(this.name, double? Function(PlannedChoice<A, T>, C, double) score) : _running = score, _flat = null;

  final double? Function(PlannedChoice<A, T>, C)? _flat;
  final double? Function(PlannedChoice<A, T>, C, double)? _running;

  /// Shown by [ScoredChoice.contributions], to explain a decision.
  final String name;

  /// Returns an additive adjustment, or null for no change.
  double? score(PlannedChoice<A, T> choice, C context, [double current = 100]) => _running == null ? _flat!(choice, context) : _running(choice, context, current);
}

/// An option with its total score and what each strategy added.
class ScoredChoice<A, T> {
  /// The score of [choice], with the [contributions] of each strategy.
  ScoredChoice(this.choice, this.score, this.contributions);

  /// The option.
  final PlannedChoice<A, T> choice;

  /// Its total score.
  final double score;

  /// What each strategy added, by name.
  final Map<String, double> contributions;

  /// Whether some strategy ruled it out.
  bool get forbidden => score == double.negativeInfinity;

  @override
  String toString() => '${choice.action} → ${choice.target}: ${score.toStringAsFixed(1)} $contributions';
}

/// Chooses an action for a computer-controlled side by layering
/// strategies: every option starts at [base], and each active strategy
/// raises or lowers it. Different opponents combine different strategies,
/// from a careless one to a careful one.
///
/// Each action is judged once per possible target, so a spread move or a
/// move aimed at an ally is scored like any other. The planner only reads
/// the context: give it a copy or a read-only view of the battle, never
/// the live state.
///
/// ```dart
/// final careful = StrategyPlanner<Technique, Combatant, BattleView>([
///   Strategy('no wasted status', (c, view) => c.target.status != null && c.action.isStatus ? double.negativeInfinity : null),
///   Strategy('super effective', (c, view) => chart.multiplier(c.action.element, c.target.elements) > 1 ? 20 : null),
///   Strategy('finish it', (c, view) => view.estimate(c) >= c.target.health ? 40 : null),
/// ], tolerance: 5);
/// final pick = careful.choose(user.techniques, (t) => view.targetsOf(t), view, random);
/// ```
class StrategyPlanner<A, T, C> {
  /// Scores options with [strategies]. Options within [tolerance] of the
  /// best are drawn at random, so the opponent is not entirely predictable.
  StrategyPlanner(Iterable<Strategy<A, T, C>> strategies, {this.base = 100, this.tolerance = 0}) : strategies = List.unmodifiable(strategies);

  /// The strategies, applied in order.
  final List<Strategy<A, T, C>> strategies;

  /// The score every option starts with.
  final double base;

  /// How far below the best an option may be to be drawn.
  final double tolerance;

  /// Evaluate a fixed set of choices one layer at a time, keeping input
  /// order and duplicate slots. This matters when rules use seeded draws.
  /// Illegal choices are skipped before any strategy runs.
  List<double> scoreLayers(List<PlannedChoice<A, T>> choices, C context, {bool Function(PlannedChoice<A, T>)? eligible}) {
    final List<double> totals = [
      for (final choice in choices)
        if (eligible == null || eligible(choice)) base else double.negativeInfinity,
    ];
    for (final Strategy<A, T, C> strategy in strategies) {
      for (var i = 0; i < choices.length; i++) {
        final double current = totals[i];
        if (current != double.negativeInfinity) {
          totals[i] += strategy.score(choices[i], context, current) ?? 0;
        }
      }
    }
    return totals;
  }

  /// Scores every action against each of its targets, best first. Options
  /// that some strategy ruled out come last.
  List<ScoredChoice<A, T>> rank(Iterable<A> actions, Iterable<T> Function(A action) targets, C context) {
    final scored = <ScoredChoice<A, T>>[];
    for (final action in actions) {
      for (final T target in targets(action)) {
        final ({A action, T target}) choice = (action: action, target: target);
        double score = base;
        final parts = <String, double>{};
        for (final Strategy<A, T, C> s in strategies) {
          final double? delta = s.score(choice, context, score);
          if (delta == null) {
            continue;
          }
          parts[s.name] = delta;
          score += delta;
          if (score == double.negativeInfinity) {
            break;
          }
        }
        scored.add(ScoredChoice(choice, score, parts));
      }
    }
    // A stable sort keeps the order of the actions between equal scores.
    final List<(int, ScoredChoice<A, T>)> indexed = scored.indexed.toList()
      ..sort((a, b) {
        final int c = b.$2.score.compareTo(a.$2.score);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return [for (final (_, s) in indexed) s];
  }

  /// The chosen option, or null when every option is ruled out.
  PlannedChoice<A, T>? choose(Iterable<A> actions, Iterable<T> Function(A action) targets, C context, Random random) {
    final List<ScoredChoice<A, T>> ranked = rank(actions, targets, context);
    if (ranked.isEmpty || ranked.first.forbidden) {
      return null;
    }
    final double best = ranked.first.score;
    final List<ScoredChoice<A, T>> close = ranked.where((s) => !s.forbidden && s.score >= best - tolerance).toList();
    return close[close.length == 1 ? 0 : random.nextInt(close.length)].choice;
  }
}

/// Evaluate one defender at a time. Sample a winning action for each target
/// before comparing targets, then sample the winning target. This consumes one
/// draw per non-empty group and one final draw, including singleton groups.
/// Omit unusable actions from [scores]. [accept] can impose a higher threshold
/// for certain targets after their tie-break (e.g. friendly fire).
/// [prepare] builds the winning option for a competitive target immediately,
/// so any selection-time checks precede the next target's draws.
R? chooseByTarget<A, T, R extends Object>(
  Iterable<T> targets,
  Iterable<(A, num)> Function(T) scores,
  Random random, {
  required R Function(A action, T target) prepare,
  bool Function(T target, num score)? accept,
}) {
  final best = <R>[];
  num high = double.negativeInfinity;
  for (final target in targets) {
    final options = <A>[];
    num top = double.negativeInfinity;
    for (final (action, score) in scores(target)) {
      if (!score.isFinite || score < top) {
        continue;
      }
      if (score > top) {
        options.clear();
        top = score;
      }
      options.add(action);
    }
    if (options.isEmpty) {
      continue;
    }
    final A selected = options[random.nextInt(options.length)];
    if (top < high || accept?.call(target, top) == false) {
      continue;
    }
    if (top > high) {
      best.clear();
      high = top;
    }
    best.add(prepare(selected, target));
  }
  return best.isEmpty ? null : best[random.nextInt(best.length)];
}

/// Compare prospective replacements in roster order without installing them.
/// A specialist (non-null `specialty` score) wins over any generalist.
/// Otherwise use `strength`. Ties retain the first candidate in either pass.
M? chooseReserve<M extends Object>(
  Iterable<M> reserves,
  ({num? specialty, num strength}) Function(M) evaluate,
) {
  M? specialist;
  M? strongest;
  num best = double.negativeInfinity;
  num peak = double.negativeInfinity;
  for (final member in reserves) {
    final (:num? specialty, :num strength) = evaluate(member);
    if (specialty != null && specialty > best) {
      best = specialty;
      specialist = member;
    }
    if (strength > peak) {
      peak = strength;
      strongest = member;
    }
  }
  return specialist ?? strongest;
}
