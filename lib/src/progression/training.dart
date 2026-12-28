import 'dart:math';

/// Base, individual potential and training are combined before scaling.
int trainedStat({required int base, required int potential, required int effort, required int level, bool health = false, int bias = 0}) {
  final int raw = (base * 2 + potential + effort ~/ 4) * level ~/ 100;
  return health ? raw + level + 10 : (raw + 5) * (10 + bias) ~/ 10;
}

/// A temperament selects one raised and one lowered attribute.
int temperamentBias(int temperament, int attribute, {int attributes = 5}) {
  final int n = temperament % (attributes * attributes);
  return (n ~/ attributes == attribute ? 1 : 0) - (n % attributes == attribute ? 1 : 0);
}

/// Distribute gains in slot order while enforcing both caps.
int trainAttributes(List<int> effort, Iterable<int> gains, {int perStat = 255, int total = 510}) {
  final List<int> points = gains.toList();
  if (points.length != effort.length || points.any((n) => n < 0) || effort.any((n) => n < 0 || n > perStat)) {
    throw ArgumentError('Invalid training');
  }
  final int available = total - effort.fold<int>(0, (a, b) => a + b);
  var added = 0;
  for (final (i, n) in points.indexed) {
    final int value = max(0, min(available - added, min(perStat - effort[i], n)));
    effort[i] += value;
    added += value;
  }
  return added;
}

/// Scale an affinity change before applying its lower and upper bounds.
int adjustAffinity(int current, int delta, {int maximum = 255, int numerator = 1, int denominator = 1}) => (current + delta * numerator ~/ denominator).clamp(0, maximum);

/// Learn in order without duplicate moves. Returns the forgotten move.
T? learnSkill<T extends Object>(List<T> known, T skill, {int capacity = 4}) {
  if (capacity < 1 || known.length > capacity) {
    throw ArgumentError.value(capacity);
  }
  if (known.contains(skill)) {
    return null;
  }
  final T? old = known.length == capacity ? known.removeAt(0) : null;
  known.add(skill);
  return old;
}
