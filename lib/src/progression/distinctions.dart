/// A conditional one-time award backed by the game's own persistent set.
class Distinction<K extends Object, C> {
  /// Check the condition without spending any resource.
  const Distinction(this.id, this.eligible);

  /// Stable identifier.
  final K id;

  /// Condition on the current state.
  final bool Function(C) eligible;

  /// True only when a new award was granted.
  bool grant(Set<K> earned, C context) => !earned.contains(id) && eligible(context) && earned.add(id);
}

/// Cumulative totals, high scores and bit-packed medals backed by save fields.
abstract final class Records {
  /// Add a signed change, optionally capped.
  static int add(List<int> counters, int slot, int delta, {int? limit}) {
    final int next = counters[slot] + delta;
    return counters[slot] = limit != null && next > limit ? limit : next;
  }

  /// Commit only a new personal best.
  static bool improve(List<int> scores, int slot, int value) {
    if (scores[slot] >= value) {
      return false;
    }
    scores[slot] = value;
    return true;
  }

  /// True when all event targets have been met.
  static bool achieved(List<int> scores, List<int> goals) => scores.length >= goals.length && goals.indexed.every((e) => scores[e.$1] >= e.$2);

  /// Mark a medal and report whether it was missing.
  static bool medal<K>(Map<K, int> medals, K key, int index) {
    if (index < 0 || index >= 63) {
      throw RangeError.value(index);
    }
    final int old = medals[key] ?? 0;
    final int value = old | (1 << index);
    medals[key] = value;
    return value != old;
  }

  /// Trophy thresholds crossed by a new record in increasing order.
  static List<int> trophies(int previous, int current, Iterable<int> thresholds) => thresholds.where((n) => previous < n && n <= current).toSet().toList()..sort();
}
