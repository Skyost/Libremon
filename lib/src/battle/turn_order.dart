import 'dart:math';

/// Orders actions by priority, then speed, both descending. Exact ties are
/// broken at random, after a stable shuffle, so no side is favoured.
List<T> turnOrder<T>(
  Iterable<T> actions, {
  required int Function(T) priority,
  required num Function(T) speed,
  required Random random,
}) {
  final List<T> list = actions.toList()..shuffle(random);
  final keys = <TurnRank>[];
  for (final action in list) {
    final int p = priority(action);
    keys.add(TurnRank(speed(action), priority: p));
  }
  final List<int> order = List.generate(list.length, (i) => i)
    ..sort((a, b) {
      final int rank = keys[a].compareTo(keys[b]);
      return rank == 0 ? a.compareTo(b) : rank;
    });
  return [for (final i in order) list[i]];
}

/// Compare priority first (higher wins), then a speed bracket (lower wins),
/// then speed (higher wins). Negate speed to reverse just one bracket.
final class TurnRank implements Comparable<TurnRank> {
  /// A ranking key for one command.
  const TurnRank(this.speed, {this.priority = 0, this.bracket = 0});

  /// Speed after any game-specific modifiers.
  final num speed;

  /// Command priority.
  final int priority;

  /// Speed group within a priority.
  final int bracket;

  @override
  int compareTo(TurnRank other) {
    final int p = other.priority.compareTo(priority);
    if (p != 0) {
      return p;
    }
    final int b = bracket.compareTo(other.bracket);
    return b == 0 ? other.speed.compareTo(speed) : b;
  }

  /// Resolve a duel with exactly one coin flip on a tie, none otherwise.
  bool precedes(TurnRank other, Random random) {
    final int result = compareTo(other);
    return result == 0 ? random.nextBool() : result < 0;
  }
}

/// A mutable sequence of pending actions. Equal ranks keep their prior order.
final class TurnQueue<T> {
  /// Work on the caller's list, so pending commands can be inspected mid-turn.
  TurnQueue(this.pending);

  /// Commands not yet dispatched.
  final List<T> pending;

  /// Shuffle once, sample any per-turn modifiers in that order, then rank.
  void prepare(Random random, Comparator<T> compare, {void Function(List<T>)? afterShuffle}) {
    pending.shuffle(random);
    afterShuffle?.call(pending);
    reorder(compare);
  }

  /// Reorder remaining commands without consuming randomness or replaying one.
  /// Insertion sort is stable and well suited to small, nearly sorted parties.
  void reorder(Comparator<T> compare) {
    for (int i = 1; i < pending.length; i++) {
      final T action = pending[i];
      int j = i;
      while (j > 0 && compare(action, pending[j - 1]) < 0) {
        pending[j] = pending[j - 1];
        j--;
      }
      pending[j] = action;
    }
  }

  /// Resolve each action after removing it. Changes to [pending] take effect
  /// immediately, including cancellation or a change in speed rules.
  void resolve(void Function(T) perform) {
    while (pending.isNotEmpty) {
      perform(pending.removeAt(0));
    }
  }
}
