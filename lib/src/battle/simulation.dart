import 'dart:async';
import 'dart:math';

/// Candidate action and its mean evaluation over the trials.
typedef ActionScore<A> = ({A action, double score});

/// An isolated state captured between two commands. Each restoration
/// copies the private baseline, never a previous candidate's result.
class SimulationCheckpoint<S> {
  SimulationCheckpoint._(this._baseline, this._copy);

  /// Supply a deep copier, optionally asynchronous for a VM graph copy.
  static Future<SimulationCheckpoint<T>> capture<T>(T state, FutureOr<T> Function(T) copy) async => SimulationCheckpoint<T>._(await copy(state), copy);

  final S _baseline;
  final FutureOr<S> Function(S) _copy;

  /// A fresh independent continuation.
  Future<S> restore() async => _copy(_baseline);
}

/// Score candidate moves using the game's own turn resolver. Each trial
/// gets a deep copy from [copy] and a private seeded RNG. Every candidate
/// sees the same sequence of trial seeds, irrespective of evaluation order.
class BattleSimulation<S, A extends Object> {
  /// Connect the game's turn resolver and evaluation policy.
  const BattleSimulation({
    required this.copy,
    required this.resolve,
    required this.evaluate,
    this.nextAction,
    this.finished,
  });

  /// Produce an isolated state for one trial.
  final S Function(S) copy;

  /// Apply an action with this trial's random stream.
  final S Function(S, A, Random) resolve;

  /// Utility from the deciding side's perspective, higher is better.
  final double Function(S) evaluate;

  /// Policy for further turns, returning null to end the rollout.
  final A? Function(S, Random)? nextAction;

  /// Test for terminal states before selecting another action.
  final bool Function(S)? finished;

  /// Freeze the current command boundary with the configured copier.
  SimulationCheckpoint<S> checkpoint(S state) => SimulationCheckpoint<S>._(copy(state), copy);

  double _trial(S initial, A action, int trial, int depth) {
    final rng = Random(trial);
    S state = resolve(initial, action, rng);
    for (var i = 1; i < depth && !(finished?.call(state) ?? false); i++) {
      final A? next = nextAction?.call(state, rng);
      if (next == null) {
        break;
      }
      state = resolve(state, next, rng);
    }
    final double value = evaluate(state);
    if (!value.isFinite) {
      throw StateError('Non-finite score');
    }
    return value;
  }

  /// Higher scores win. Ties keep the order of the candidate list.
  List<ActionScore<A>> rank(
    S initial,
    Iterable<A> candidates, {
    int trials = 1,
    int depth = 1,
    int seed = 0,
  }) {
    if (trials < 1 || depth < 1) {
      throw ArgumentError('Positive trials and depth required');
    }
    if (finished?.call(initial) ?? false) {
      return [];
    }
    final random = Random(seed);
    final List<int> seeds = List.generate(trials, (_) => random.nextInt(1 << 31));
    final result = <ActionScore<A>>[];
    for (final action in candidates) {
      var score = 0.0;
      for (final trial in seeds) {
        score += _trial(copy(initial), action, trial, depth);
      }
      result.add((action: action, score: score / trials));
    }
    return _ordered(result);
  }

  /// Score each trial from the captured position, without playing its history.
  Future<List<ActionScore<A>>> rankFrom(
    SimulationCheckpoint<S> point,
    Iterable<A> candidates, {
    int trials = 1,
    int depth = 1,
    int seed = 0,
  }) async {
    if (trials < 1 || depth < 1) {
      throw ArgumentError('Positive trials and depth required');
    }
    if (finished?.call(await point.restore()) ?? false) {
      return [];
    }
    final random = Random(seed);
    final List<int> seeds = List.generate(trials, (_) => random.nextInt(1 << 31));
    final result = <ActionScore<A>>[];
    for (final action in candidates) {
      var score = 0.0;
      for (final trial in seeds) {
        score += _trial(await point.restore(), action, trial, depth);
      }
      result.add((action: action, score: score / trials));
    }
    return _ordered(result);
  }

  List<ActionScore<A>> _ordered(List<ActionScore<A>> result) {
    final List<(int, ActionScore<A>)> order = result.indexed.toList()
      ..sort((a, b) {
        final int d = b.$2.score.compareTo(a.$2.score);
        return d == 0 ? a.$1.compareTo(b.$1) : d;
      });
    return [for (final e in order) e.$2];
  }
}
